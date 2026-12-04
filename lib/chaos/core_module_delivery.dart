import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../protocol/cc_client.dart';
import '../protocol/ops.dart';
import 'file_engine.dart';

const _requestPath = '/data/chaos/p2.request';
const _resultPath = '/data/chaos/p2.result';
const _catalogPath = '/data/chaos/p2.catalog';
const coreModuleTarget = 'p67-3.101.043';
const coreModuleImageLimit = 1024 * 1024;
final _moduleId = RegExp(r'^[a-z][a-z0-9_]{0,30}$');
final _sha256 = RegExp(r'^[0-9a-f]{64}$');

/// Catalog of the exact images approved by one experimental Core build.
class CoreModuleCatalog {
  const CoreModuleCatalog._(this.apSha256, this.modules);

  factory CoreModuleCatalog.fromBuildReport(String text) {
    final report = jsonDecode(text);
    if (report
        case {
          'target_id': coreModuleTarget,
          'p2_probe': {
            'protocol': 1 || 2,
            'ap_sha256': final String ap,
            'request': _requestPath,
            'result': _resultPath,
            'catalog': _catalogPath,
            'modules': final List<Object?> modules,
          },
        } when _sha256.hasMatch(ap) && modules.isNotEmpty) {
      final entries = <String, CoreModuleArtifact>{};
      for (final entry in modules) {
        if (entry
            case {
              'id': final String id,
              'artifact': final String filename,
              'inbox': final String inbox,
              'size_bytes': final int size,
              'sha256': final String digest,
              'sdk_abi': 2,
            }
            when _moduleId.hasMatch(id) &&
                filename == 'p2-$id.ko' &&
                inbox == '/data/chaos/$filename.incoming' &&
                size > 0 &&
                size <= coreModuleImageLimit &&
                _sha256.hasMatch(digest) &&
                !entries.containsKey(id)) {
          entries[id] = CoreModuleArtifact._(
            id,
            filename,
            inbox,
            size,
            digest,
            ap,
            (entry['name'] as String?) ?? id,
            (entry['version'] as String?) ?? '',
          );
        } else {
          throw const FormatException('Core 模块清单无效。');
        }
      }
      return CoreModuleCatalog._(ap, Map.unmodifiable(entries));
    }
    throw const FormatException('需要适用于手环 10 Pro 的 Core 实验构建报告。');
  }

  final String apSha256;
  final Map<String, CoreModuleArtifact> modules;
}

class CoreModuleArtifact {
  const CoreModuleArtifact._(this.id, this.filename, this.inbox, this.size,
      this.digest, this.apSha256, this.name, this.version);

  factory CoreModuleArtifact.fromPackageManifest(Object? manifest) {
    if (manifest
        case {
          'target_id': coreModuleTarget,
          'ap_sha256': final String ap,
          'sdk_abi': 2,
          'id': final String id,
          'name': final String name,
          'version': final String version,
          'size_bytes': final int size,
          'sha256': final String digest,
        }
        when _moduleId.hasMatch(id) &&
            _sha256.hasMatch(ap) &&
            _sha256.hasMatch(digest) &&
            name.trim().isNotEmpty &&
            utf8.encode(name).length <= 96 &&
            !name.codeUnits.any((unit) => unit < 32 || unit == 127) &&
            _version.hasMatch(version) &&
            size > 0 &&
            size <= coreModuleImageLimit) {
      final filename = 'p2-$id.ko';
      return CoreModuleArtifact._(id, filename,
          '/data/chaos/$filename.incoming', size, digest, ap, name, version);
    }
    throw const FormatException('模块包的机型、ABI 或清单不受支持。');
  }

  static final _version =
      RegExp(r'^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}(?:-[a-zA-Z0-9.-]{1,32})?$');

  final String id;
  final String filename;
  final String inbox;
  final int size;
  final String digest;
  final String apSha256;
  final String name;
  final String version;
}

class WatchModuleCatalog {
  const WatchModuleCatalog._(this.protocol, this.apSha256, this._digests);

  final int protocol;
  final String apSha256;
  final Map<String, String> _digests;

  Iterable<String> get moduleIds => _digests.keys;

  bool approves(CoreModuleArtifact module) =>
      apSha256 == module.apSha256 && _digests[module.id] == module.digest;

  bool get supportsBatchStatus => protocol >= 2;
}

enum CoreModuleState {
  active('active'),
  alreadyActive('already_active'),
  disabled('disabled'),
  inactiveWithFiles('inactive_with_files'),
  stopFailed('stop_failed'),
  cleanupPending('cleanup_pending'),
  activeCleanupPending('active_cleanup_pending'),
  deliveryRequired('delivery_required'),
  unverified('unverified'),
  deliveryFailed('delivery_failed'),
  deploymentFailed('deployment_failed'),
  loadFailed('load_failed'),
  activationFailed('activation_failed'),
  restartRequired('restart_required'),
  statusUnavailable('status_unavailable');

  const CoreModuleState(this.wire);

  final String wire;
}

class CoreModuleReply {
  const CoreModuleReply(this.state, this.preview);

  final CoreModuleState state;
  final String preview;
}

/// The Core watch mailbox accepts one request at a time. Reuse the instance
/// associated with the FileEngine for the lifetime of a device connection.
class CoreModuleDelivery {
  CoreModuleDelivery._(this._engine);

  static final _instances = Expando<CoreModuleDelivery>();
  static final _random = Random.secure();

  static CoreModuleDelivery forEngine(FileEngine engine) =>
      _instances[engine] ??= CoreModuleDelivery._(engine);

  final FileEngine _engine;
  bool _busy = false;

  static String readableError(Object error) => switch (error) {
        CcException(status: CcStatus.access) => '手环尚未授权文件操作。',
        CcException(status: CcStatus.noSpace) => '手环存储空间不足。',
        CcException(status: CcStatus.busy) => '手环正忙，请稍后刷新。',
        CcException(status: CcStatus.io) => '手环读写模块文件失败。',
        CcException(status: CcStatus.crc) => '传输文件校验失败。',
        CcException(:final statusName) => '手环返回 $statusName。',
        FormatException(:final message) => message,
        _ => error.toString().replaceFirst('Bad state: ', ''),
      };

  Future<WatchModuleCatalog?> watchCatalog() => _exclusive(() async {
        final Uint8List bytes;
        try {
          bytes = await _engine.readFile(_catalogPath, limit: 8192);
        } on CcException catch (e) {
          if (e.status == CcStatus.notFound) return null;
          rethrow;
        }
        final lines = ascii.decode(bytes, allowInvalid: true).split('\n');
        if (lines.last.isNotEmpty || lines.length < 3) return null;
        final header = lines.first.split(' ');
        if (header.length != 4 ||
            header[0] != 'chaos-core' ||
            (header[1] != '1' && header[1] != '2') ||
            header[2] != coreModuleTarget) {
          return null;
        }
        final ap = header.last;
        if (!_sha256.hasMatch(ap)) return null;
        final digests = <String, String>{};
        for (final line in lines.skip(1).take(lines.length - 2)) {
          final fields = line.split(' ');
          if (fields.length != 2 ||
              !_moduleId.hasMatch(fields[0]) ||
              !_sha256.hasMatch(fields[1]) ||
              digests.containsKey(fields[0])) {
            return null;
          }
          digests[fields[0]] = fields[1];
        }
        return WatchModuleCatalog._(int.parse(header[1]), ap, digests);
      });

  Future<Set<String>> matchingModules(CoreModuleCatalog catalog) async {
    final watch = await watchCatalog();
    return {
      for (final module in catalog.modules.values)
        if (watch?.approves(module) == true) module.id,
    };
  }

  Future<CoreModuleReply> status(
    String id, {
    Duration timeout = const Duration(seconds: 8),
  }) =>
      _exclusive(() => _request('status', id, timeout));

  Future<Map<String, CoreModuleState>> statuses({
    Duration timeout = const Duration(seconds: 8),
  }) =>
      _exclusive(() async {
        final (kind, body) =
            await _requestText('status', '*', timeout, resultLimit: 4096);
        final lines = body.split('\n');
        if (kind != 'statuses' || lines.last.isNotEmpty || lines.length < 2) {
          throw const FormatException('手环返回的模块列表不完整。');
        }
        final states = <String, CoreModuleState>{};
        for (final line in lines.take(lines.length - 1)) {
          final fields = line.split(' ');
          if (fields.length != 2 ||
              !_moduleId.hasMatch(fields[0]) ||
              states.containsKey(fields[0])) {
            throw const FormatException('手环返回的模块状态无效。');
          }
          states[fields[0]] = _decodeState(fields[1]);
        }
        return states;
      });

  Future<CoreModuleReply> disable(
    String id, {
    Duration timeout = const Duration(seconds: 8),
  }) =>
      _exclusive(() => _request('disable', id, timeout));

  Future<CoreModuleReply> enable(
    CoreModuleArtifact module,
    Uint8List image, {
    UploadProgress? onProgress,
    Duration timeout = const Duration(seconds: 20),
  }) =>
      _exclusive(() async {
        final bytes = Uint8List.fromList(image);
        if (bytes.length != module.size ||
            sha256.convert(bytes).toString() != module.digest) {
          throw const FormatException('所选模块文件与 Core 构建报告不匹配。');
        }
        final current = await _request('status', module.id, timeout);
        if (current.state != CoreModuleState.disabled &&
            current.state != CoreModuleState.inactiveWithFiles) {
          return current;
        }
        await _engine.writeFile(module.inbox, bytes, onProgress: onProgress);
        return _request('enable', module.id, timeout);
      });

  Future<T> _exclusive<T>(Future<T> Function() run) async {
    if (_busy) throw StateError('请等待当前 Core 模块操作完成。');
    _busy = true;
    try {
      return await run();
    } finally {
      _busy = false;
    }
  }

  Future<CoreModuleReply> _request(
      String action, String id, Duration timeout) async {
    if (!_moduleId.hasMatch(id)) {
      throw const FormatException('模块标识无效。');
    }
    final (status, preview) = await _requestText(action, id, timeout);
    return CoreModuleReply(_decodeState(status), preview);
  }

  static CoreModuleState _decodeState(String status) =>
      CoreModuleState.values.where((item) => item.wire == status).firstOrNull ??
      (throw const FormatException('Core 返回了未知状态。'));

  Future<(String, String)> _requestText(
      String action, String id, Duration timeout,
      {int resultLimit = 512}) async {
    if (await _engine.exists(_requestPath)) {
      throw StateError('手环仍有未处理的 Core 请求。');
    }
    final token = List.generate(
            8, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    final temporary = '$_requestPath.$token';
    final request = Uint8List.fromList(ascii.encode('$token $action $id\n'));
    await _engine.writeFile(temporary, request, overwrite: false);
    try {
      await _engine.rename(temporary, _requestPath);
    } catch (_) {
      try {
        await _engine.remove(temporary);
      } catch (_) {
        // A failed transport may leave the unpublished temporary request.
      }
      rethrow;
    }

    final timer = Stopwatch()..start();
    while (timer.elapsed < timeout) {
      final reply = await _readReply(token, id, resultLimit);
      if (reply != null) return reply;
      final remaining = timeout - timer.elapsed;
      if (remaining <= Duration.zero) break;
      const poll = Duration(milliseconds: 250);
      await Future<void>.delayed(remaining < poll ? remaining : poll);
    }
    throw TimeoutException('未收到 Core 的操作结果。', timeout);
  }

  Future<(String, String)?> _readReply(
      String token, String id, int resultLimit) async {
    final Uint8List bytes;
    try {
      bytes = await _engine.readFile(_resultPath, limit: resultLimit);
    } on CcException catch (e) {
      if (e.status == CcStatus.notFound) return null;
      rethrow;
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    final newline = text.indexOf('\n');
    final header = (newline < 0 ? text : text.substring(0, newline)).split(' ');
    if (header.first != token) return null;
    if (header.length != 3 || header[1] != id || newline < 0) {
      throw const FormatException('Core 操作结果无效。');
    }
    return (header[2], text.substring(newline + 1));
  }
}
