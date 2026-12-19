import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../protocol/cc_client.dart';
import '../protocol/ccn1.dart';
import '../protocol/ops.dart';
import '../protocol/crc32.dart';
import 'transfer_window.dart';

/// 设备侧 `ccf_parse_path` 要的是 **u16 长度 + 原始字节**, 不是 C 字符串。
/// 路径最长 254(再长设备直接判 BAD), 且不能含 NUL。
Uint8List encodePath(String path) {
  final bytes = utf8.encode(path);
  if (bytes.isEmpty || bytes.length >= 255) {
    throw ArgumentError('路径长度必须在 1..254 之间: $path');
  }
  if (bytes.contains(0)) throw ArgumentError('路径里不能有 NUL: $path');
  final out = Uint8List(2 + bytes.length);
  ByteData.view(out.buffer).setUint16(0, bytes.length, Endian.little);
  out.setRange(2, out.length, bytes);
  return out;
}

/// 一条目录项。
class CcEntry {
  CcEntry(this.name, this.isDir, this.size, this.mtime);
  final String name;
  final bool isDir;
  final int size;
  final int mtime;

  @override
  String toString() =>
      'CcEntry($name, dir: $isDir, size: $size, mtime: $mtime)';
}

/// 一页目录。设备按 offset/limit 分页, [total] 是整目录项数。
class CcListing {
  CcListing(this.total, this.offset, this.entries);
  final int total;
  final int offset;
  final List<CcEntry> entries;
}

/// STAT 的结果。
class CcStat {
  CcStat(this.isDir, this.size, this.mtime);
  final bool isDir;
  final int size;
  final int mtime;
}

/// HELLO 协商出来的会话能力。
class CcHello {
  CcHello({
    required this.version,
    required this.chunk,
    required this.caps,
    required this.devMode,
    required this.maxPath,
    required this.window,
    this.coreFeatures,
  });

  final int version;
  final int chunk;
  final int caps;
  final bool devMode;
  final int maxPath;
  final int window;
  final int? coreFeatures;

  // Feature bits appended to the CUBE HELLO extension. Keep these separate
  // from the legacy transport capability byte so a new Core can expose a
  // file tree without pretending it is an old supervisor.
  static const int featureCube = 1 << 0;
  static const int featureBrowse = 1 << 1;
  static const int featureTerminal = 1 << 2;
  static const int featureThemes = 1 << 3;
  static const int featureProfiles = 1 << 4;

  // Early Cube hosts had no flags and exposed only the module mailboxes.
  bool get isCubeCore => coreFeatures != null || caps == 0;
  bool get hasFileBrowse =>
      !isCubeCore || ((coreFeatures ?? 0) & featureBrowse) != 0;
  bool get hasDeveloperMode => !isCubeCore && (caps & CcCap.devMode) != 0;

  /// 能力位 0x20: 能收资源投递包(0x60..0x66)
  bool get hasDelivery => (caps & CcCap.delivery) != 0;

  /// 能力位 0x10 在 HELLO 里是"这一端是 Android 载波"(设备按物理载波置位)
  bool get androidCarrier => (caps & 0x10) != 0;
  bool get hasRmdir => (caps & CcCap.rmdir) != 0;
  bool get hasNsH => isCubeCore
      ? ((coreFeatures ?? 0) & featureTerminal) != 0
      : (caps & CcCap.nsh) != 0;

  @override
  String toString() =>
      'CcHello(v$version, chunk: $chunk, caps: 0x${caps.toRadixString(16)}, window: $window)';
}

/// 一次传输的进度回调(已处理字节, 总字节)。
typedef UploadProgress = void Function(int done, int total);

/// GET_ACCESS 的快照。
class CcAccess {
  CcAccess({
    required this.android,
    required this.policy,
    required this.authState,
    required this.mask,
    required this.token,
    required this.granted,
  });

  final bool android;
  final int policy;
  final int authState;
  final int mask;
  final int token;
  final bool granted;

  bool allows(int bit) => (mask & bit) == bit;

  bool allowsCaptures(CcHello hello) =>
      granted && hello.isCubeCore && allows(CcPerm.read | CcPerm.mediaRead);

  bool allowsFileBrowse(CcHello hello) =>
      granted &&
      hello.hasFileBrowse &&
      allows(hello.isCubeCore ? CcPerm.fileRead : CcPerm.read);

  String get authName => switch (authState) {
        0 => '无待确认',
        1 => '等待手环确认',
        2 => '已允许',
        3 => '已拒绝',
        4 => '确认超时',
        _ => '未知($authState)',
      };

  @override
  String toString() =>
      'CcAccess(android: $android, mask: 0x${mask.toRadixString(16)}, granted: $granted, $authName)';
}

/// PING 的快照。
class CcPing {
  CcPing({
    required this.connected,
    required this.devMode,
    required this.policy,
    required this.authState,
    required this.token,
  });

  final bool connected;
  final bool devMode;
  final int policy;
  final int authState;
  final int token;
}

/// ChaosConnect 的文件引擎: 把 CCN1 的操作码包成可 await 的方法。
///
/// 所有路径都是设备侧的绝对路径(如 `/data/chaos/icons/`), 由设备自己做归一化
/// 与权限检查; 这里只负责拼载荷。**不要**在客户端做路径合法性判断,
/// 设备侧 `ccf_normalize` + `ccf_write_allowed` 才是唯一权威。
class FileEngine {
  FileEngine(this.client);

  final CcClient client;

  /// 单次 READ/WRITE 的字节数: 设备按 `g_chunk` 再夹一次, 这里跟 HELLO 对齐。
  int chunk = Ccn1.chunk;

  CcHello? hello;
  int get transferWindow {
    final negotiated = hello;
    return negotiated?.androidCarrier == true
        ? transferWindowSize(negotiated!.window)
        : 1;
  }

  /// 建会话。Android 载波带 'CCA1'(设备据此判别身份), 插件侧可以传空。
  Future<CcHello> handshake({bool android = true}) async {
    final p = await client.call(
        CcOp.hello, android ? const [0x43, 0x43, 0x41, 0x31] : const []);
    if (p.length < 11) {
      throw CcException(CcOp.hello, CcStatus.bad, 'HELLO 应答只有 ${p.length} 字节');
    }
    final bd = ByteData.sublistView(p);
    final h = CcHello(
      version: p[0],
      chunk: bd.getUint16(1, Endian.little),
      caps: p[3],
      devMode: p[4] != 0,
      maxPath: bd.getUint16(5, Endian.little),
      window: bd.getUint32(7, Endian.little),
      coreFeatures: p.length >= 16 && bd.getUint32(11, Endian.big) == 0x43554245
          ? p[15]
          : null,
    );
    if (h.version != Ccn1.version ||
        h.chunk < 1 ||
        h.chunk > Ccn1.chunk ||
        h.maxPath < 1 ||
        h.window < 1) {
      throw CcException(CcOp.hello, CcStatus.bad, '手环返回了无效的传输参数。');
    }
    hello = h;
    chunk = h.chunk;
    return h;
  }

  /// 0x42: 客户端权限快照。握手前也能问。
  Future<CcAccess> access() async {
    final p = await client.call(CcOp.getAccess);
    if (p.length < 13) {
      throw CcException(
          CcOp.getAccess, CcStatus.bad, 'GET_ACCESS 应答只有 ${p.length} 字节');
    }
    final bd = ByteData.sublistView(p);
    return CcAccess(
      android: p[1] != 0,
      policy: p[2],
      authState: p[3],
      mask: bd.getUint32(4, Endian.little),
      token: bd.getUint32(8, Endian.little),
      granted: p[12] != 0,
    );
  }

  /// 0x30: 心跳。设备用它判断对面还活着, 也顺手带回开发者模式状态。
  Future<CcPing> ping({Duration timeout = CcClient.defaultTimeout}) async {
    final p = await client.call(CcOp.ping, const [], timeout);
    if (p.length < 8)
      throw CcException(CcOp.ping, CcStatus.bad, 'PING 应答只有 ${p.length} 字节');
    return CcPing(
      connected: p[0] != 0,
      devMode: p[1] != 0,
      policy: p[2],
      authState: p[3],
      token: ByteData.sublistView(p).getUint32(4, Endian.little),
    );
  }

  /// 0x31: 让设备把这段字节原样回显, 用来量真实链路速度。
  Future<Uint8List> echo(List<int> data) => client.call(CcOp.echo, data);

  Future<bool> getDevMode() async => (await client.call(CcOp.getDev))[0] != 0;

  /// 打开开发者模式可能返回 PENDING: 设备给一个授权 token, 等用户在表上点同意。
  Future<int?> setDevMode(bool on) async {
    final f = await client.request(CcOp.setDev, [on ? 1 : 0]);
    if (f.status == CcStatus.ok) return null;
    if (f.status == CcStatus.pending && f.payload.length >= 4) {
      return ByteData.sublistView(f.payload).getUint32(0, Endian.little);
    }
    throw CcException(CcOp.setDev, f.status);
  }

  Future<CcListing> list(String path, {int offset = 0, int limit = 16}) async {
    final ep = encodePath(path);
    final req = Uint8List(ep.length + 5);
    req.setRange(0, ep.length, ep);
    final bd = ByteData.view(req.buffer);
    bd.setUint32(ep.length, offset, Endian.little);
    req[ep.length + 4] = limit <= 0 ? 16 : (limit > 16 ? 16 : limit);
    final p = await client.call(CcOp.list, req);
    if (p.length < 6)
      throw CcException(CcOp.list, CcStatus.bad, 'LIST 应答只有 ${p.length} 字节');
    final b = ByteData.sublistView(p);
    final total = b.getUint16(0, Endian.little);
    final off = b.getUint16(2, Endian.little);
    final count = b.getUint16(4, Endian.little);
    if (off != offset ||
        count > req.last ||
        count > total - off && count != 0) {
      throw CcException(CcOp.list, CcStatus.bad, '目录分页信息无效，请刷新。');
    }
    final entries = <CcEntry>[];
    var i = 6;
    for (var k = 0; k < count; k++) {
      if (i >= p.length) {
        throw CcException(CcOp.list, CcStatus.bad, '目录应答不完整，请刷新。');
      }
      final nl = p[i++];
      if (nl == 0 || i + nl + 9 > p.length) {
        throw CcException(CcOp.list, CcStatus.bad, '目录应答不完整，请刷新。');
      }
      final String name;
      try {
        name = utf8.decode(Uint8List.sublistView(p, i, i + nl));
      } on FormatException {
        throw CcException(CcOp.list, CcStatus.bad, '目录含有无法读取的文件名。');
      }
      i += nl;
      final isDir = p[i] != 0;
      i += 1;
      final size = b.getUint32(i, Endian.little);
      i += 4;
      final mtime = b.getUint32(i, Endian.little);
      i += 4;
      entries.add(CcEntry(name, isDir, size, mtime));
    }
    return CcListing(total, off, entries);
  }

  /// 列整个目录(自动翻页)。
  Future<List<CcEntry>> listAll(String path, {int limit = 16}) async {
    final out = <CcEntry>[];
    var offset = 0;
    while (true) {
      final page = await list(path, offset: offset, limit: limit);
      out.addAll(page.entries);
      offset += page.entries.length;
      if (offset >= page.total) break;
      if (page.entries.isEmpty) {
        throw CcException(CcOp.list, CcStatus.bad, '目录列表发生变化，请刷新。');
      }
    }
    return out;
  }

  Future<CcStat> stat(String path) async {
    final p = await client.call(CcOp.stat, encodePath(path));
    if (p.length < 9)
      throw CcException(CcOp.stat, CcStatus.bad, 'STAT 应答只有 ${p.length} 字节');
    final b = ByteData.sublistView(p);
    return CcStat(p[0] != 0, b.getUint32(1, Endian.little),
        b.getUint32(5, Endian.little));
  }

  Future<bool> exists(String path) async {
    try {
      await stat(path);
      return true;
    } on CcException catch (e) {
      if (e.status == CcStatus.notFound) return false;
      rethrow;
    }
  }

  Future<void> mkdir(String path) => client.call(CcOp.mkdir, encodePath(path));

  Future<void> remove(String path) =>
      client.call(CcOp.remove, encodePath(path));

  Future<void> rmdir(String path) => client.call(CcOp.rmdir, encodePath(path));

  Future<void> rename(String from, String to) {
    final a = encodePath(from);
    final b = encodePath(to);
    final req = Uint8List(a.length + b.length);
    req.setRange(0, a.length, a);
    req.setRange(a.length, req.length, b);
    return client.call(CcOp.rename, req);
  }

  Future<void> copy(String from, String to, {bool overwrite = false}) {
    final a = encodePath(from);
    final b = encodePath(to);
    final req = Uint8List(a.length + b.length + 1);
    req.setRange(0, a.length, a);
    req.setRange(a.length, a.length + b.length, b);
    req[req.length - 1] = overwrite ? 1 : 0;
    return client.call(CcOp.copy, req);
  }

  /// 读整个文件: OPEN_READ → 若干 READ → CLOSE_READ。
  Future<Uint8List> readFile(String path,
      {UploadProgress? onProgress, int? limit}) async {
    final bytes = BytesBuilder(copy: false);
    await readFileTo(path, bytes.add, onProgress: onProgress, limit: limit);
    return bytes.takeBytes();
  }

  /// 在协商窗口内预取，按文件顺序把每一块交给接收端。
  /// [limit] 只读取指定长度的文件开头，供诊断日志预览使用。
  Future<int> readFileTo(
    String path,
    FutureOr<void> Function(Uint8List) write, {
    UploadProgress? onProgress,
    int? limit,
  }) async {
    if (limit != null && limit < 0) throw ArgumentError.value(limit, 'limit');
    final p = await client.call(CcOp.openRead, encodePath(path));
    try {
      if (p.length < 4) {
        throw CcException(
            CcOp.openRead, CcStatus.bad, 'OPEN_READ 应答只有 ${p.length} 字节');
      }
      final size = ByteData.sublistView(p).getUint32(0, Endian.little);
      final total = limit != null && limit < size ? limit : size;
      await transferInWindows<Uint8List>(
        total: total,
        chunk: chunk,
        window: transferWindow,
        request: _readBlock,
        accept: (bytes, confirmed) async {
          await write(bytes);
          onProgress?.call(confirmed, total);
        },
      );
      return total;
    } finally {
      // CLOSE_READ 失败不该盖住真正的错误, 但也不能让设备把读句柄挂着
      try {
        await client.call(CcOp.closeRead);
      } catch (_) {}
    }
  }

  Future<Uint8List> _readBlock(int offset, int length) async {
    final request = ByteData(6);
    Uint8List? block;
    var received = 0;
    while (received < length) {
      final want = length - received;
      request.setUint32(0, offset + received, Endian.little);
      request.setUint16(4, want, Endian.little);
      final part = await client.call(CcOp.read, request.buffer.asUint8List());
      if (part.isEmpty) {
        throw CcException(
            CcOp.read, CcStatus.io, '文件在 ${offset + received} 字节处提前结束');
      }
      final count = part.length > want ? want : part.length;
      if (received == 0 && count == length)
        return Uint8List.sublistView(part, 0, count);
      block ??= Uint8List(length);
      block.setRange(received, received + count, part);
      received += count;
    }
    return block!;
  }

  /// 写整个文件: OPEN_WRITE(先声明长度) → 顺序 WRITE → COMMIT(整体 CRC32)。
  Future<void> writeFile(
    String path,
    Uint8List data, {
    bool overwrite = true,
    UploadProgress? onProgress,
  }) async {
    final ep = encodePath(path);
    final head = Uint8List(ep.length + 5);
    head.setRange(0, ep.length, ep);
    ByteData.view(head.buffer).setUint32(ep.length, data.length, Endian.little);
    head[ep.length + 4] = overwrite ? 1 : 0;
    await client.call(CcOp.openWrite, head);

    var crc = 0xFFFFFFFF;
    var written = 0;
    try {
      await transferInWindows<Uint8List>(
        total: data.length,
        chunk: chunk,
        window: transferWindow,
        request: (offset, length) {
          final frame = Uint8List(4 + length);
          ByteData.sublistView(frame).setUint32(0, offset, Endian.little);
          frame.setRange(4, frame.length, data, offset);
          return client.call(CcOp.write, frame);
        },
        accept: (_, confirmed) {
          crc = Crc32.update(crc, data, written, confirmed);
          written = confirmed;
          onProgress?.call(written, data.length);
        },
      );
      final bd = ByteData(4);
      bd.setUint32(0, Crc32.finalize(crc), Endian.little);
      await client.call(CcOp.commit, bd.buffer.asUint8List());
    } catch (_) {
      // 半截文件不能留在设备上: ABORT 会删掉临时文件
      try {
        await client.call(CcOp.abort);
      } catch (_) {}
      rethrow;
    }
  }
}
