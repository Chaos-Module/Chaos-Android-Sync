import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../icon/device_target.dart';

/// 插件声明的能力。声明不等于授权：实际授权记在设备的 grant 文件里，
/// 由用户在手机或手环上逐项确认。
enum PluginCapability {
  /// 在 Chaos 里注册一个自己的页面。
  uiPage('ui.page'),

  /// 往 Chaos 首页插一张卡片。
  uiCard('ui.card'),

  /// 读写自己的配置项，以及宿主分配的 KV 存储。
  chaosConfig('chaos.config'),

  /// 订阅系统事件（亮屏/息屏、充电、蓝牙、电量、心跳）。
  eventSubscribe('event.subscribe'),

  // ---- 以下六项是高危能力，必须手环二次确认 ----

  /// 写 /data 下的任意路径。
  fsWrite('fs.write'),

  /// 执行 shell 命令。
  shellExec('shell.exec'),

  /// 改亮度、音量、息屏时间这类全局设置。
  settingsWrite('settings.write'),

  /// 截屏与录屏。
  capture('capture'),

  /// 蓝牙与网络收发。
  radio('radio'),

  /// 读取其他应用的数据。
  appsRead('apps.read');

  const PluginCapability(this.id);

  final String id;

  bool get dangerous => index >= PluginCapability.fsWrite.index;

  static PluginCapability? byId(String id) {
    for (final value in PluginCapability.values) {
      if (value.id == id) return value;
    }
    return null;
  }
}

/// 可订阅的系统事件。位掩码形式，和宿主的事件表一一对应。
abstract final class PluginEvent {
  static const int screen = 1 << 0;
  static const int charging = 1 << 1;
  static const int bluetooth = 1 << 2;
  static const int battery = 1 << 3;
  static const int heartbeat = 1 << 4;

  static const Map<String, int> byName = <String, int>{
    'screen': screen,
    'charging': charging,
    'bluetooth': bluetooth,
    'battery': battery,
    'heartbeat': heartbeat,
  };

  static const int all = screen | charging | bluetooth | battery | heartbeat;
}

final class PluginPackError implements Exception {
  const PluginPackError(this.message);

  final String message;

  @override
  String toString() => 'PluginPackError: ' + message;
}

/// 一个机型段：这份 .chx 在指定设备+固件上跑哪个入口。
final class PluginTarget {
  const PluginTarget({
    required this.device,
    required this.firmware,
    required this.entry,
  });

  final DeviceTarget device;

  /// 精确匹配，不做范围判断。插件调用的是固件里的具体地址，差一个补丁号就可能崩。
  final String firmware;

  /// 入口字节码文件名，必须出现在 files 里。
  final String entry;

  @override
  bool operator ==(Object other) =>
      other is PluginTarget &&
      other.device == device &&
      other.firmware == firmware &&
      other.entry == entry;

  @override
  int get hashCode => Object.hash(device, firmware, entry);

  @override
  String toString() =>
      'PluginTarget(' + device.id + '@' + firmware + ' -> ' + entry + ')';
}

/// 插件类型。
///
/// 两类插件共用同一套容器、同一套安装通道、同一个目录，只是装载路径不同：
///
/// - [vm]：CXB1 字节码，由宿主读进 arena 后跑 VM。安全沙箱，无原生能力。
/// - [native]：独立 `.ko` 模块，由开机脚本 `insmod`。完整固件访问，
///   但**绑定固件版本**（固件符号地址在版本间漂移 96.7%）。
///
/// 设备侧靠清单里的 `kind=` 区分：`kind=native` 时 VM 装载器直接跳过，
/// 交给 `plugin_native` 探测。没有这个字段的话，VM 扫描器会把原生插件
/// 当字节码插件去读 `entry=xxx.cxb`，然后报"字节码损坏"。
enum PluginKind {
  /// VM 插件（默认）。入口是 `.cxb` 字节码。
  vm('vm'),

  /// 原生插件。入口是 `.ko` 内核模块。
  native('native');

  const PluginKind(this.id);

  final String id;

  /// 入口文件的扩展名（不含点）。
  String get entryExtension => this == PluginKind.native ? 'ko' : 'cxb';

  static PluginKind byId(String id) {
    for (final k in values) {
      if (k.id == id) return k;
    }
    throw PluginPackError('未知的插件类型: ' + id);
  }
}

/// Chaos 插件包 .chx V1。
///
/// 容器骨架与 .chp 一致（4 字节魔数 + u32LE 清单长度 + 规范化 JSON + 连续负载 +
/// 逐项 SHA-256），只换魔数与清单 schema。这样手机端的解析、大小上限、摘要校验
/// 逻辑可以照搬，固件侧的安装通道也一行不用改。
final class PluginPack {
  factory PluginPack({
    required String id,
    required String name,
    required String versionName,
    required List<PluginTarget> targets,
    required Set<PluginCapability> capabilities,
    required Set<String> events,
    required Map<String, Uint8List> files,
    PluginKind kind = PluginKind.vm,
  }) {
    _validateId(id);
    _validateDisplayName(name);
    _validateVersionName(versionName);
    _validateTargets(targets, files, kind);
    _validateEvents(events);
    final names = files.keys.toList()..sort();
    final seen = <String>{};
    final views = <String, Uint8List>{};
    var total = 0;
    for (final leaf in names) {
      final data = files[leaf]!;
      _validateEntry(leaf, data.length, seen);
      total += data.length;
      if (total > _maxPayloadBytes) {
        throw const PluginPackError('插件素材总长度超过 256 KiB');
      }
      views[leaf] = data;
    }
    _validateEntryPayloads(views, targets, kind);
    return PluginPack._(
      id: id,
      name: name,
      versionName: versionName,
      targets: List<PluginTarget>.unmodifiable(targets),
      capabilities: Set<PluginCapability>.unmodifiable(capabilities),
      events: Set<String>.unmodifiable(events),
      kind: kind,
      files: Map<String, Uint8List>.unmodifiable({
        for (final entry in views.entries)
          entry.key: Uint8List.fromList(entry.value).asUnmodifiableView(),
      }),
    );
  }

  const PluginPack._({
    required this.id,
    required this.name,
    required this.versionName,
    required this.targets,
    required this.capabilities,
    required this.events,
    required this.files,
    required this.kind,
  });

  final String id;
  final String name;
  final String versionName;
  final List<PluginTarget> targets;
  final Set<PluginCapability> capabilities;
  final Set<String> events;

  /// 按文件名升序，值为不可变的负载视图。
  final Map<String, Uint8List> files;

  /// 插件类型。VM 插件跑字节码，原生插件是独立 .ko 模块。
  final PluginKind kind;

  /// 安装通道用的短投递名（**不是**界面显示名）。
  ///
  /// 两个限制完全不同，混用会直接报「投递名长度必须在 1~12 个 UTF-8 字节」：
  ///   - 显示名 [name]：≤24 字节，写进 plugin.cfg 的 `name=`，手环端上限 48 字节，
  ///     是用户在设置页看到的那一行。
  ///   - 投递名：≤12 字节，走 0x60 BEGIN 的协议头。固件侧是 `pack_name[13]`
  ///     （12 字节 + NUL），索引行也只有 12 个字符位（chaos_package.inc），
  ///     所以这个上限在固件里，手机端放宽没有意义。
  ///
  /// 中文显示名很容易超限（"演示原生插件" 是 18 字节），所以不能拿它去投递。
  /// 这里直接用 id：`_idPattern` 已保证它是 2..32 位的纯 ASCII 小写字母/数字/连字符，
  /// 只可能因为长度超 12 而被截断，且截断点必然落在字符边界上（全是单字节字符）。
  String get deliveryName {
    if (id.length <= deliveryNameMaxBytes) return id;
    // 全是 ASCII，按字符截断就是按字节截断，不会切坏 UTF-8 序列。
    return id.substring(0, deliveryNameMaxBytes);
  }

  /// 安装通道投递名的上限，与固件 `pack_name[13]` 对齐。
  static const deliveryNameMaxBytes = 12;

  static const extension = 'chx';

  static const _magic = <int>[0x43, 0x48, 0x58, 0x31]; // CHX1
  static const _headerBytes = 8;
  static const _maxManifestBytes = 16 * 1024;
  static const _maxPayloadBytes = 256 * 1024;

  /// 整个文件的绝对上限。
  static const maxBytes = _headerBytes + _maxManifestBytes + _maxPayloadBytes;

  /// 单条字节码的上限。手环里没有 MMU，代码段小一点，出错面也小一点。
  static const maxCodeBytes = 64 * 1024;

  /// 单个原生插件模块的上限。
  /// 与设备投递通道对 .ko 的限额一致。
  static const maxNativeBytes = 256 * 1024;

  // 全部锚定：Dart 的 hasMatch 只要求子串命中，不锚定的话 "demo_x" 会因为
  // 前缀 "demo" 合法而被放过。
  static final _idPattern = RegExp(r'^[a-z][a-z0-9-]{1,31}$');
  static final _leafPattern = RegExp(r'^[a-z0-9_]{1,40}[.](cxb|ko|bin|png|json)$');
  static final _digestPattern = RegExp(r'^[a-f0-9]{64}$');
  static final _versionPattern = RegExp(r'^[0-9]{1,3}([.][0-9]{1,3}){1,2}$');

  static bool recognizes(Uint8List bytes) =>
      bytes.length >= _magic.length &&
      bytes[0] == _magic[0] &&
      bytes[1] == _magic[1] &&
      bytes[2] == _magic[2] &&
      bytes[3] == _magic[3];

  /// 找到该设备+固件对应的入口；没有就返回 null，调用方据此提示"不兼容"。
  PluginTarget? targetFor(DeviceTarget device, String firmware) {
    for (final target in targets) {
      if (target.device == device && target.firmware == firmware) return target;
    }
    return null;
  }

  Uint8List encode() {
    final manifest = utf8.encode(_manifestText(
      id: id,
      name: name,
      versionName: versionName,
      kind: kind,
      targets: targets,
      capabilities: capabilities,
      events: events,
      records: [
        for (final entry in files.entries)
          (name: entry.key, size: entry.value.length, digest: _hash(entry.value)),
      ],
    ));
    final payload = files.values.fold(0, (sum, file) => sum + file.length);
    final result = Uint8List(_headerBytes + manifest.length + payload);
    result.setAll(0, _magic);
    ByteData.sublistView(result).setUint32(4, manifest.length, Endian.little);
    result.setAll(_headerBytes, manifest);
    var at = _headerBytes + manifest.length;
    for (final data in files.values) {
      result.setAll(at, data);
      at += data.length;
    }
    return result;
  }

  static PluginPack decode(Uint8List bytes) {
    if (!recognizes(bytes) || bytes.length < _headerBytes) {
      throw const PluginPackError('不是完整的 CHX V1 插件包');
    }
    if (bytes.length > maxBytes) {
      throw const PluginPackError('插件包超过文件大小上限');
    }
    final manifestSize = ByteData.sublistView(bytes).getUint32(4, Endian.little);
    final payloadAt = _headerBytes + manifestSize;
    if (manifestSize == 0 ||
        manifestSize > _maxManifestBytes ||
        payloadAt > bytes.length ||
        bytes[_headerBytes] != 0x7b) {
      throw const PluginPackError('插件包清单长度或起始字节无效');
    }
    final payloadLength = bytes.length - payloadAt;
    if (payloadLength > _maxPayloadBytes) {
      throw const PluginPackError('插件素材总长度超过 256 KiB');
    }

    final String text;
    final Object? manifest;
    try {
      text = utf8.decode(Uint8List.sublistView(bytes, _headerBytes, payloadAt));
      _checkJsonDepth(text);
      manifest = jsonDecode(text);
    } on FormatException {
      throw const PluginPackError('插件包清单不是有效的 UTF-8 JSON');
    }
    // 8 字段 = 旧包（无 kind），9 字段 = 新包（带 kind）。
    // 旧包按 vm 处理，保证已经发出去的 .chx 不会因为加字段而全部失效。
    if (manifest is! Map<String, dynamic> ||
        (manifest.length != 8 && manifest.length != 9)) {
      throw const PluginPackError('插件包清单字段数量不对');
    }
    if (manifest['version'] != 1) {
      throw const PluginPackError('插件包清单版本不支持');
    }
    final id = manifest['id'];
    final name = manifest['name'];
    final versionName = manifest['versionName'];
    final targets = manifest['targets'];
    final caps = manifest['capabilities'];
    final events = manifest['events'];
    // kind 是新增字段：旧包没有时按 vm 处理。
    final rawKind = manifest['kind'];
    final PluginKind parsedKind;
    if (rawKind == null) {
      parsedKind = PluginKind.vm;
    } else if (rawKind is String) {
      parsedKind = PluginKind.byId(rawKind);
    } else {
      throw const PluginPackError('插件类型字段类型不对');
    }
    final entries = manifest['files'];
    if (id is! String ||
        name is! String ||
        versionName is! String ||
        targets is! List ||
        caps is! List ||
        events is! List ||
        entries is! List) {
      throw const PluginPackError('插件包清单字段类型不对');
    }

    final parsedTargets = <PluginTarget>[];
    for (final raw in targets) {
      if (raw is! Map<String, dynamic> || raw.length != 3) {
        throw const PluginPackError('机型段格式不对');
      }
      final deviceId = raw['device'];
      final firmware = raw['firmware'];
      final entry = raw['entry'];
      if (deviceId is! String || firmware is! String || entry is! String) {
        throw const PluginPackError('机型段字段类型不对');
      }
      parsedTargets.add(PluginTarget(
        device: _device(deviceId),
        firmware: firmware,
        entry: entry,
      ));
    }

    final parsedCaps = <PluginCapability>{};
    for (final raw in caps) {
      if (raw is! String) throw const PluginPackError('能力声明格式不对');
      final capability = PluginCapability.byId(raw);
      if (capability == null) {
        throw PluginPackError('未知能力: ' + raw);
      }
      if (!parsedCaps.add(capability)) {
        throw PluginPackError('能力重复声明: ' + raw);
      }
    }

    final parsedEvents = <String>{};
    for (final raw in events) {
      if (raw is! String || !PluginEvent.byName.containsKey(raw)) {
        throw const PluginPackError('未知事件类型');
      }
      if (!parsedEvents.add(raw)) {
        throw const PluginPackError('事件类型重复声明');
      }
    }

    final records = <({String name, int size, String digest})>[];
    final seen = <String>{};
    var remaining = payloadLength;
    String? previous;
    for (final raw in entries) {
      if (raw is! Map<String, dynamic> || raw.length != 3) {
        throw const PluginPackError('素材条目格式不对');
      }
      final leaf = raw['name'];
      final size = raw['size'];
      final digest = raw['digest'];
      if (leaf is! String ||
          size is! int ||
          digest is! String ||
          !_digestPattern.hasMatch(digest)) {
        throw const PluginPackError('素材条目字段无效');
      }
      _validateEntry(leaf, size, seen);
      if (previous != null && previous.compareTo(leaf) >= 0) {
        throw const PluginPackError('素材未按文件名排序');
      }
      if (size > remaining) {
        throw const PluginPackError('素材被截断');
      }
      remaining -= size;
      previous = leaf;
      records.add((name: leaf, size: size, digest: digest));
    }
    if (remaining != 0) {
      throw const PluginPackError('插件包尾部有多余字节');
    }

    final views = <String, Uint8List>{};
    var at = payloadAt;
    for (final record in records) {
      final data = Uint8List.sublistView(bytes, at, at + record.size);
      if (_hash(data) != record.digest) {
        throw PluginPackError('素材 SHA-256 校验失败: ' + record.name);
      }
      views[record.name] = data;
      at += record.size;
    }

    // 清单必须逐字节等于"只由已验证字段重建出来的那份"：这样重复键、
    // 多余空白、键序不同都会被拒，解码器之间不会有第二套解释。
    final canonical = _manifestText(
      id: id,
      name: name,
      versionName: versionName,
      kind: parsedKind,
      targets: parsedTargets,
      capabilities: parsedCaps,
      events: parsedEvents,
      records: records,
    );
    if (canonical != text) {
      throw const PluginPackError('插件包清单不规范或包含重复字段');
    }

    return PluginPack(
      id: id,
      name: name,
      versionName: versionName,
      kind: parsedKind,
      targets: parsedTargets,
      capabilities: parsedCaps,
      events: parsedEvents,
      files: views,
    );
  }

  static DeviceTarget _device(String id) {
    for (final target in DeviceTarget.values) {
      if (target.id == id) return target;
    }
    throw PluginPackError('不支持的机型: ' + id);
  }

  static void _validateId(String id) {
    if (!_idPattern.hasMatch(id)) {
      throw const PluginPackError('插件 ID 只能是小写字母、数字和连字符，2-32 位，且以字母开头');
    }
  }

  static void _validateDisplayName(String name) {
    final bytes = utf8.encode(name);
    if (bytes.isEmpty || bytes.length > 24) {
      throw const PluginPackError('插件名称长度必须在 1-24 个 UTF-8 字节之间');
    }
    for (final rune in name.runes) {
      if (rune < 0x20 || rune == 0x7f) {
        throw const PluginPackError('插件名称不能包含控制字符');
      }
    }
  }

  static void _validateVersionName(String value) {
    if (!_versionPattern.hasMatch(value)) {
      throw const PluginPackError('插件版本号必须是 1.0 或 1.0.0 这样的数字段');
    }
  }

  static void _validateTargets(List<PluginTarget> targets,
      Map<String, Uint8List> files, PluginKind kind) {
    if (targets.isEmpty || targets.length > 8) {
      throw const PluginPackError('机型段数量必须在 1-8 之间');
    }
    final seen = <String>{};
    for (final target in targets) {
      final key = target.device.id + '@' + target.firmware;
      if (!seen.add(key)) {
        throw PluginPackError('机型段重复: ' + key);
      }
      if (!_versionPattern.hasMatch(target.firmware)) {
        throw PluginPackError('固件版本格式不对: ' + target.firmware);
      }
      if (!files.containsKey(target.entry)) {
        throw PluginPackError('入口文件不存在: ' + target.entry);
      }
      // 入口扩展名必须与插件类型一致：VM 用 .cxb，原生用 .ko。
      // 不一致会让设备侧按错误的路径装载（VM 扫描器把 .ko 当字节码读）。
      if (!target.entry.endsWith('.' + kind.entryExtension)) {
        throw PluginPackError('入口必须是 .' + kind.entryExtension);
      }
    }
  }

  static void _validateEvents(Set<String> events) {
    for (final event in events) {
      if (!PluginEvent.byName.containsKey(event)) {
        throw PluginPackError('未知事件类型: ' + event);
      }
    }
  }

  static void _validateEntry(String leaf, int size, Set<String> seen) {
    if (!_leafPattern.hasMatch(leaf)) {
      throw PluginPackError('素材文件名不合法: ' + leaf);
    }
    if (!seen.add(leaf)) {
      throw PluginPackError('素材文件名重复: ' + leaf);
    }
    if (size <= 0) {
      throw PluginPackError('素材大小必须为正: ' + leaf);
    }
    if (leaf.endsWith('.cxb') && size > maxCodeBytes) {
      throw PluginPackError('字节码超过 64 KiB: ' + leaf);
    }
    // 原生插件模块单独一个上限。手环没有 MMU，模块越大出错面越大。
    if (leaf.endsWith('.ko') && size > maxNativeBytes) {
      throw PluginPackError('原生插件模块超过 256 KiB: ' + leaf);
    }
  }

  /// 入口文件头校验：按插件类型检查不同的魔数。
  ///
  /// - VM 插件：必须有 `CXB1` 代码头，避免把任意二进制当成字节码塞进来
  /// - 原生插件：必须是 ELF（`.ko` 是 ET_REL），首 4 字节 `\x7fELF`
  ///
  /// 两者都做头部校验而不是只看扩展名：扩展名可以随便改，头部骗不了人。
  static void _validateEntryPayloads(
      Map<String, Uint8List> views, List<PluginTarget> targets,
      PluginKind kind) {
    final entries = <String>{for (final target in targets) target.entry};
    for (final name in entries) {
      final data = views[name];
      if (data == null || data.length < 8) {
        throw PluginPackError('入口文件太短: ' + name);
      }
      if (kind == PluginKind.native) {
        if (!name.endsWith('.ko')) {
          throw PluginPackError('原生插件入口必须是 .ko: ' + name);
        }
        if (data[0] != 0x7F ||
            data[1] != 0x45 || // E
            data[2] != 0x4C || // L
            data[3] != 0x46) { // F
          throw PluginPackError('原生插件不是 ELF 模块: ' + name);
        }
      } else {
        if (data[0] != 0x43 ||
            data[1] != 0x58 ||
            data[2] != 0x42 ||
            data[3] != 0x31) {
          throw PluginPackError('入口字节码缺少 CXB1 头: ' + name);
        }
      }
    }
  }

  static String _manifestText({
    required String id,
    required String name,
    required String versionName,
    required PluginKind kind,
    required List<PluginTarget> targets,
    required Set<PluginCapability> capabilities,
    required Set<String> events,
    required List<({String name, int size, String digest})> records,
  }) {
    final caps = capabilities.map((c) => c.id).toList()..sort();
    final evts = events.toList()..sort();
    final buffer = StringBuffer()
      ..write('{"version":1,"id":')
      ..write(_quote(id))
      ..write(',"name":')
      ..write(_quote(name))
      ..write(',"versionName":')
      ..write(_quote(versionName))
      ..write(',"kind":')
      ..write(_quote(kind.id))
      ..write(',"targets":[');
    for (var i = 0; i < targets.length; i++) {
      if (i > 0) buffer.write(',');
      buffer
        ..write('{"device":')
        ..write(_quote(targets[i].device.id))
        ..write(',"firmware":')
        ..write(_quote(targets[i].firmware))
        ..write(',"entry":')
        ..write(_quote(targets[i].entry))
        ..write('}');
    }
    buffer.write('],"capabilities":[');
    for (var i = 0; i < caps.length; i++) {
      if (i > 0) buffer.write(',');
      buffer.write(_quote(caps[i]));
    }
    buffer.write('],"events":[');
    for (var i = 0; i < evts.length; i++) {
      if (i > 0) buffer.write(',');
      buffer.write(_quote(evts[i]));
    }
    buffer.write('],"files":[');
    for (var i = 0; i < records.length; i++) {
      if (i > 0) buffer.write(',');
      buffer
        ..write('{"name":')
        ..write(_quote(records[i].name))
        ..write(',"size":')
        ..write(records[i].size)
        ..write(',"digest":')
        ..write(_quote(records[i].digest))
        ..write('}');
    }
    buffer.write(']}');
    return buffer.toString();
  }

  static String _quote(String value) {
    final buffer = StringBuffer('"');
    for (final rune in value.runes) {
      if (rune == 0x22) {
        buffer.write(r'\"');
      } else if (rune == 0x5c) {
        buffer.write(r'\\');
      } else if (rune < 0x20) {
        buffer.write(r'\u00');
        buffer.write(rune.toRadixString(16).padLeft(2, '0'));
      } else {
        buffer.writeCharCode(rune);
      }
    }
    buffer.write('"');
    return buffer.toString();
  }

  /// jsonDecode 会在嵌套过深时耗尽栈；先扫一遍括号深度。
  static void _checkJsonDepth(String text) {
    var depth = 0;
    var inString = false;
    var escaped = false;
    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (c == 0x5c) {
          escaped = true;
        } else if (c == 0x22) {
          inString = false;
        }
        continue;
      }
      if (c == 0x22) {
        inString = true;
      } else if (c == 0x7b || c == 0x5b) {
        depth++;
        if (depth > 32) {
          throw const PluginPackError('插件包清单嵌套过深');
        }
      } else if (c == 0x7d || c == 0x5d) {
        depth--;
        if (depth < 0) {
          throw const PluginPackError('插件包清单括号不配对');
        }
      }
    }
    if (depth != 0) throw const PluginPackError('插件包清单括号不配对');
  }

  static String _hash(Uint8List data) => sha256
      .convert(data)
      .bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
}
