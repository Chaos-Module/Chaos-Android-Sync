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
const _target = 'p67-3.101.043';
final _moduleId = RegExp(r'^[a-z][a-z0-9_]{0,30}$');
final _sha256 = RegExp(r'^[0-9a-f]{64}$');

/// Catalog of the exact images approved by one experimental Core build.
class CoreModuleCatalog {
  const CoreModuleCatalog._(this.apSha256, this.modules);

  factory CoreModuleCatalog.fromBuildReport(String text) {
    final report = jsonDecode(text);
    if (report
        case {
          'target_id': _target,
          'p2_probe': {
            'protocol': 1,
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
                _sha256.hasMatch(digest) &&
                !entries.containsKey(id)) {
          entries[id] = CoreModuleArtifact._(id, filename, inbox, size, digest);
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
  const CoreModuleArtifact._(
      this.id, this.filename, this.inbox, this.size, this.digest);

  final String id;
  final String filename;
  final String inbox;
  final int size;
  final String digest;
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

  Future<Set<String>> matchingModules(CoreModuleCatalog catalog) =>
      _exclusive(() async {
        final Uint8List bytes;
        try {
          bytes = await _engine.readFile(_catalogPath, limit: 4096);
        } on CcException catch (e) {
          if (e.status == CcStatus.notFound) return <String>{};
          rethrow;
        }
        final lines = ascii.decode(bytes, allowInvalid: true).split('\n');
        if (lines.first != 'chaos-core 1 $_target ${catalog.apSha256}' ||
            lines.last.isNotEmpty) {
          return <String>{};
        }
        final matched = <String>{};
        final seen = <String>{};
        for (final line in lines.skip(1).take(lines.length - 2)) {
          final fields = line.split(' ');
          if (fields.length != 2 ||
              !_moduleId.hasMatch(fields[0]) ||
              !_sha256.hasMatch(fields[1]) ||
              !seen.add(fields[0])) return <String>{};
          if (catalog.modules[fields[0]]?.digest == fields[1])
            matched.add(fields[0]);
        }
        return matched;
      });

  Future<CoreModuleReply> status(
    CoreModuleArtifact module, {
    Duration timeout = const Duration(seconds: 8),
  }) =>
      _exclusive(() => _request('status', module.id, timeout));

  Future<CoreModuleReply> disable(
    CoreModuleArtifact module, {
    Duration timeout = const Duration(seconds: 8),
  }) =>
      _exclusive(() => _request('disable', module.id, timeout));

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
      final reply = await _readReply(token, id);
      if (reply != null) return reply;
      final remaining = timeout - timer.elapsed;
      if (remaining <= Duration.zero) break;
      const poll = Duration(milliseconds: 250);
      await Future<void>.delayed(remaining < poll ? remaining : poll);
    }
    throw TimeoutException('未收到 Core 的操作结果。', timeout);
  }

  Future<CoreModuleReply?> _readReply(String token, String id) async {
    final Uint8List bytes;
    try {
      bytes = await _engine.readFile(_resultPath, limit: 512);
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
    final state = CoreModuleState.values
        .where((value) => value.wire == header[2])
        .firstOrNull;
    if (state == null) throw const FormatException('Core 返回了未知状态。');
    return CoreModuleReply(state, text.substring(newline + 1));
  }
}
