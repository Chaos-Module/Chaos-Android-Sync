import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../protocol/cc_client.dart';
import '../protocol/ops.dart';
import 'core_module_delivery.dart';
import 'delivery.dart';
import 'file_engine.dart';
import 'spp_transport.dart';

enum LinkState { idle, scanning, connecting, handshaking, ready, failed }

class _ConnectAttempt {
  bool canceled = false;
  final done = Completer<void>();
}

/// 一台手环(已配对设备)。
@immutable
class BandDevice {
  const BandDevice({required this.address, required this.name});

  final String address;
  final String name;

  @override
  bool operator ==(Object other) => other is BandDevice && other.address == address;

  @override
  int get hashCode => address.hashCode;
}

/// 连接会话: 管一条 SPP 载波、一个 CcClient、以及挂在它上面的文件引擎/投递/NSH。
///
/// 做成 ChangeNotifier 是因为三件事都是异步且会失败的(蓝牙权限、连接、握手),
/// 页面只需要听一个状态, 不必各自维护 FutureBuilder 的四种状态。
class ChaosSession extends ChangeNotifier {
  ChaosSession({SppPlatform? platform}) : _platform = platform ?? MethodChannelSpp();

  final SppPlatform _platform;
  static const _heartbeatInterval = Duration(seconds: 3);
  static const _heartbeatTimeout = Duration(seconds: 4);

  LinkState _state = LinkState.idle;
  String? _error;
  String? _adapter;
  List<BandDevice> _devices = const <BandDevice>[];
  /// 搜到的附近设备(可能含没配对的)。与 [devices] 分开存: 已配对的那些
  /// 断开重进页面还在, 搜出来的只在这一次搜索有效。
  List<SppPeer> _peers = const <SppPeer>[];
  bool _searching = false;
  BandDevice? _connected;
  BandDevice? _lastDevice;
  Timer? _heartbeat;
  Timer? _approvalPoll;
  FileEngine? _measuring;
  Future<void>? _accessRequest;
  bool _pairing = false;
  SppTransport? _transport;
  CcClient? _client;
  FileEngine? _engine;
  DeliveryClient? _delivery;
  NshClient? _nsh;
  CcHello? _hello;
  CcAccess? _access;
  CcPing? _ping;
  bool? _confirmedDevMode;
  StreamSubscription<void>? _closedSub;
  _ConnectAttempt? _attempt;
  Future<void>? _disconnecting;
  bool _disposed = false;

  /// 终端界面的滚动记录与最近状态。放在会话里, 这样切走再回来还看得见
  /// 上一段输出 —— 终端一离开就清空, 用户会以为命令没执行。
  String nshOutput = '';
  NshStatus? nshStatus;

  LinkState get state => _state;
  String? get error => _error;
  String? get adapter => _adapter;
  List<BandDevice> get devices => _devices;
  List<SppPeer> get peers => _peers;
  bool get searching => _searching;
  bool get pairing => _pairing;
  bool get measuring => _measuring != null;
  BandDevice? get connected => _connected;
  BandDevice? get reconnectDevice => _lastDevice;
  bool get releasing => _disconnecting != null;
  FileEngine? get engine => _engine;
  CoreModuleDelivery? get coreModuleDelivery {
    final engine = this.engine;
    return isReady && !releasing && !measuring && engine != null ? CoreModuleDelivery.forEngine(engine) : null;
  }
  DeliveryClient? get delivery => _delivery;
  NshClient? get nsh => _nsh;
  CcHello? get hello => _hello;
  CcAccess? get access => _access;
  /// Bluetooth and HELLO can finish before the user decides on the watch.
  String? get approvalStatus {
    final a = access;
    if (!isReady || a?.granted == true) return null;
    if (a == null) return hello?.isCubeCore == true ? '正在读取权限…' : null;
    return switch (a.authState) {
      1 => '等待手环确认…',
      3 => '手环已拒绝',
      4 => '确认超时',
      _ => '尚未授权',
    };
  }

  CcPing? get ping => _ping;
  bool get developerMode => _confirmedDevMode ?? _ping?.devMode ?? _hello?.devMode ?? false;
  bool get isReady => _state == LinkState.ready;
  bool get isConnecting => _state == LinkState.connecting || _state == LinkState.handshaking;
  bool get canceling => _attempt?.canceled ?? false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _set(LinkState s, {String? error}) {
    _state = s;
    _error = error;
    _notify();
  }

  /// 读适配器状态并列出已配对设备。没有权限时会先申请。
  Future<void> scan() async {
    if (_disposed || _searching || _pairing || releasing || isConnecting || isReady || _state == LinkState.scanning) {
      return;
    }
    _set(LinkState.scanning);
    try {
      String state = await _platform.adapterState();
      if (state == 'unauthorized') {
        final bool ok = await _platform.requestPermissions();
        if (!ok) {
          _adapter = state;
          _devices = const <BandDevice>[];
          _peers = const <SppPeer>[];
          _set(LinkState.failed, error: '请在系统设置中允许蓝牙连接');
          return;
        }
        state = await _platform.adapterState();
      }
      _adapter = state;
      if (state != 'on') {
        _peers = const <SppPeer>[];
        _devices = const <BandDevice>[];
        _set(LinkState.failed, error: switch (state) {
          'off' => '蓝牙未开启，请打开后重试',
          // 平台通道不存在(Web、或者第三方构建的 runner)。别把责任推给用户说"本机没蓝牙"。
        'unsupported' => '这个版本的同步器没带蓝牙支持',
          _ => '蓝牙不可用($state)',
        });
        return;
      }
      final list = await _platform.bondedDevices();
      _devices = <BandDevice>[
        for (final d in list) BandDevice(address: d.address, name: d.name),
      ];
      _set(LinkState.idle);
    } catch (e) {
      _set(LinkState.failed, error: _readable(e));
    }
  }

  /// 主动搜一遍附近的设备。与 [scan] 不同: 这个真的会发信号, 所以耗时
  /// (默认 12 秒), 而且可能什么都没搜到 —— 那不代表出错。
  ///
  /// 搜完顺手把已配对列表也刷新一遍: 搜到的新设备一旦配上, 两个列表都要更新。
  Future<void> search({Duration timeout = const Duration(seconds: 12)}) async {
    if (_disposed || _searching || _pairing || releasing || isConnecting ||
        isReady || _state == LinkState.scanning) {
      return;
    }
    _searching = true;
    _error = null;
    _peers = const <SppPeer>[];
    _notify();
    try {
      final List<SppPeer> found = await _platform.discover(timeout: timeout);
      _peers = found;
      _error = null;
      _adapter = 'on';
      _state = LinkState.idle;
    } catch (e) {
      _peers = const <SppPeer>[];
      _error = _readable(e);
    }
    // 搜索期间可能配上了新设备, 已配对列表跟着重读一次。
    try {
      final list = await _platform.bondedDevices();
      _devices = <BandDevice>[
        for (final d in list) BandDevice(address: d.address, name: d.name),
      ];
    } catch (_) {
      // 读不到就保留旧列表, 不值得为它再报一次错。
    } finally {
      _searching = false;
      _notify();
    }
  }

  /// 配对一台搜到的设备, 成功后并进已配对列表。
  Future<bool> pair(SppPeer peer) async {
    if (_disposed || _searching || _pairing || releasing || isConnecting ||
        isReady || _state == LinkState.scanning) {
      return false;
    }
    _pairing = true;
    _notify();
    try {
      if (!await _platform.pair(peer.address)) return false;
    } finally {
      _pairing = false;
      _notify();
    }
    await scan();
    return _devices.any((d) => d.address == peer.address);
  }

  /// 串口打开不等于 ChaosConnect 就绪，只有收到 HELLO 回复才进入 ready。
  Future<void> connect(BandDevice device) async {
    if (_attempt != null || _disconnecting != null || _searching || _pairing ||
        _disposed || _state == LinkState.scanning || isReady) {
      return;
    }
    final attempt = _ConnectAttempt();
    _attempt = attempt;
    _lastDevice = device;
    _set(LinkState.connecting);
    try {
      await SppTransport.checkAdapter(_platform);
      if (attempt.canceled) return;
      // 先保存载波，RFCOMM 的阻塞连接也能通过关闭本次 socket 取消。
      final t = _transport = SppTransport(_platform);
      await t.connect(device.address).timeout(
        const Duration(seconds: 22),
        onTimeout: () => throw StateError('连接超时，请确认手环已开启 ChaosConnect'),
      );
      if (attempt.canceled) return;

      final client = _client = CcClient(t, onRequestTimeout: (timeout) {
        final client = _client;
        if (client != null && identical(_transport, t) &&
            timeout.op != CcOp.ping && client.responsesReceived == timeout.responsesAtSend) {
          _loseLink('手环没有应答，连接已失效。可以直接重连。');
        }
      });
      _closedSub = t.closed.asStream().listen((_) {
        if (identical(_transport, t)) {
          _loseLink(_readable(t.failure ?? StateError('蓝牙串口已断开')));
        }
      });
      final engine = _engine = FileEngine(client);
      _set(LinkState.handshaking);
      if (attempt.canceled) return;
      final hello = await engine.handshake();
      if (attempt.canceled) return;
      if (t.failure case final failure?) throw failure;
      _hello = hello;
      _delivery = DeliveryClient(client)
        ..chunk = engine.chunk
        ..transferWindow = engine.transferWindow;
      _nsh = NshClient(client);
      _connected = device;
      _startHeartbeat(engine);
      _set(LinkState.ready);
      unawaited(_refreshAccess());
    } catch (e) {
      if (attempt.canceled) return;
      final String reason;
      if (_state == LinkState.handshaking) {
        reason = e is TimeoutException
            ? '蓝牙串口已打开，但手环没有回复 ChaosConnect 握手。'
            : '蓝牙串口已打开，但握手没完成：${_readable(e)}';
      } else {
        reason = _readable(e);
      }
      await _clearLink();
      if (!attempt.canceled) _set(LinkState.failed, error: reason);
    } finally {
      if (!attempt.canceled) _attempt = null;
      attempt.done.complete();
    }
  }

  /// 平台层抛上来的 PlatformException 自带人话 message; 直接 toString() 会把
  /// "PlatformException(connect, ..., null, null)" 这种壳子也贴到界面上。
  static String _readable(Object e) {
    if (e is PlatformException) return e.message ?? e.code;
    // op 0 是 CcClient 给"载波断了"留的位置, 不是真的哪个操作失败。
    // 这时候 detail 就是断开原因, 界面只需要那一句。
    if (e is CcException && e.op == 0 && e.detail.isNotEmpty) {
      return e.detail.replaceFirst('Bad state: ', '');
    }
    return e.toString().replaceFirst('Bad state: ', '');
  }

  /// 固件在 15 秒收不到有效请求时会清掉会话，但蓝牙串口不一定关闭。
  /// 普通请求已经有应答时不额外打扰；空闲时用 PING 续期，也顺便探测失联。
  void _startHeartbeat(FileEngine engine) {
    final client = engine.client;
    int previousResponses = client.responsesReceived;
    bool probing = false;
    _heartbeat = Timer.periodic(_heartbeatInterval, (_) async {
      if (_disposed || measuring || releasing || !isReady || !identical(_engine, engine) || probing) return;
      final responses = client.responsesReceived;
      final active = responses != previousResponses;
      previousResponses = responses;
      // 不把心跳排到满窗口后面。若请求都没应答，普通请求的超时也会结束会话。
      if (active || !client.hasWindowSlot) return;
      probing = true;
      try {
        await _probeHeartbeat(engine);
      } finally {
        previousResponses = client.responsesReceived;
        probing = false;
      }
    });
  }

  Future<void> _probeHeartbeat(FileEngine engine) async {
    final client = engine.client;
    for (int attempt = 0; attempt < 2; attempt++) {
      if (_disposed || measuring || releasing || !isReady || !identical(_engine, engine) || !client.hasWindowSlot) return;
      try {
        final ping = await engine.ping(timeout: _heartbeatTimeout);
        if (!identical(_engine, engine)) return;
        if (!ping.connected) {
          _loseLink('手环已结束这次会话。可以直接重连。');
          return;
        } else if (_ping?.devMode != ping.devMode || _ping?.authState != ping.authState ||
            _ping?.policy != ping.policy || _ping?.token != ping.token) {
          _ping = ping;
          _confirmedDevMode = null;
          _notify();
          // Older watches report developer-mode approval in PING. GET_ACCESS
          // is authoritative for the connection and its effective permissions.
          await _refreshAccess();
        }
        return;
      } on CcRequestTimeout catch (e) {
        // 一帧丢失不等于断线；若同时有其他匹配的应答，也不必重连。
        if (!identical(_engine, engine) || client.responsesReceived != e.responsesAtSend) return;
      } on CcException catch (e) {
        if (e.status == CcStatus.access && identical(_engine, engine)) {
          _loseLink('手环会话已失效，请重新连接并授权。');
        }
        return;
      } catch (_) {
        // 非 OK 应答仍说明手环能回包；底层真断开另有 closed 回调。
        return;
      }
    }
    if (identical(_engine, engine)) {
      _loseLink('手环没有回复心跳，连接已失效。可以直接重连。');
    }
  }

  void _loseLink(String reason) {
    if (_disposed || !isReady || releasing) return;
    // 先登记同一份关闭任务，再让 UI 显示失联。等旧串口完全释放后才允许重连。
    final task = _disconnecting = _clearLink();
    _set(LinkState.failed, error: reason);
    unawaited(_finishRelease(task));
  }

  Future<void> _finishRelease(Future<void> task) async {
    try {
      await task;
    } finally {
      if (identical(_disconnecting, task)) {
        _disconnecting = null;
        _notify();
      }
    }
  }

  Future<void> _refreshAccess() {
    final engine = _engine;
    if (engine == null || releasing || measuring || !isReady) return Future.value();
    final active = _accessRequest;
    if (active != null) return active;
    late final Future<void> task;
    task = _readAccess(engine).whenComplete(() {
      if (identical(_accessRequest, task)) _accessRequest = null;
    });
    _accessRequest = task;
    return task;
  }

  Future<void> _readAccess(FileEngine e) async {
    _approvalPoll?.cancel();
    _approvalPoll = null;
    try {
      final access = await e.access();
      if (!identical(_engine, e)) return;
      final old = _access;
      _access = access;
      if (old == null || old.mask != access.mask || old.granted != access.granted ||
          old.authState != access.authState || old.token != access.token ||
          old.policy != access.policy || old.android != access.android) {
        _notify();
      }
    } on CcException catch (error) {
      if (error.status == CcStatus.access && identical(_engine, e)) {
        _loseLink('手环会话已失效，请重新连接并授权。');
      }
    } catch (_) {
      // A legacy server may not implement GET_ACCESS.
    } finally {
      if (identical(_engine, e) && !releasing && _access?.authState == 1) {
        _approvalPoll = Timer(const Duration(seconds: 1), () {
          if (identical(_engine, e)) unawaited(_refreshAccess());
        });
      }
    }
  }

  /// Measure a single-request round trip followed by a bounded series of
  /// verified echoes. Report payload in both directions, excluding framing.
  Future<({double latencyMs, double duplexKiBps})> measureLink() async {
    final engine = _engine;
    if (engine == null || !isReady || releasing || _access?.granted != true) {
      throw StateError('请先在手环确认本次连接');
    }
    if (measuring || engine.client.hasPendingRequests) {
      throw StateError('链路正忙，请稍后测速');
    }
    _measuring = engine;
    _notify();
    try {
      Future<void> echo(Uint8List bytes) async {
        final response = await engine.client.call(CcOp.echo, bytes, const Duration(seconds: 3));
        if (!identical(_engine, engine) || releasing) throw StateError('连接已断开');
        if (!listEquals(response, bytes)) throw StateError('手环回显内容不一致，已停止测速');
      }
      final probe = Uint8List.fromList([0x43, 0x43, 0x4e, 0x31]);
      final watch = Stopwatch()..start();
      await echo(probe);
      final latencyMs = watch.elapsedMicroseconds / 1000;
      final bytes = Uint8List.fromList(List.generate(engine.chunk, (i) => i & 255));
      watch.reset();
      var count = 0;
      do {
        bytes[0] = count;
        await echo(bytes);
        count++;
      } while (watch.elapsedMilliseconds < 1500 && count < 64);
      watch.stop();
      final micros = watch.elapsedMicroseconds;
      if (micros == 0) throw StateError('测量时间过短，请重试');
      return (
        latencyMs: latencyMs,
        duplexKiBps: 2 * count * bytes.length * 1000000 / (1024 * micros),
      );
    } on CcException catch (e) {
      if (e.status == CcStatus.unsupported || e.status == CcStatus.bad) {
        throw StateError('当前手环版本不支持回显测速');
      }
      if (e.status == CcStatus.access) throw StateError('手环未授权测速，请刷新权限');
      rethrow;
    } finally {
      if (identical(_measuring, engine)) {
        _measuring = null;
        _notify();
      }
    }
  }

  /// 重新读一次权限位(用户在设备上点了允许之后要刷新)。
  Future<void> refreshAccess() => _refreshAccess();

  Future<void> setDevMode(bool on) async {
    final FileEngine? e = _engine;
    if (e == null) return;
    final token = await e.setDevMode(on);
    if (!identical(_engine, e)) return;
    if (token == null) _confirmedDevMode = on;
    _notify();
    await _refreshAccess();
  }

  Future<void> disconnect({bool silent = false}) async {
    final task = _disconnecting ??= _stopLink();
    try {
      await task;
    } finally {
      if (identical(_disconnecting, task)) _disconnecting = null;
    }
    if (!silent) _set(LinkState.idle);
  }

  Future<void> _stopLink() async {
    final attempt = _attempt;
    if (attempt != null) attempt.canceled = true;
    // 先把清理任务挂到 _disconnecting，再通知界面，避免监听者重入。
    await Future<void>.value();
    _notify();
    final client = _client;
    if (isReady && client != null && _access != null && client.hasWindowSlot) {
      // Give the peer a bounded chance to release the current authorization
      // and any staged transfer before shutting down the RFCOMM socket.
      try {
        await client.call(CcOp.disconnect, const [], const Duration(milliseconds: 350));
      } catch (_) {
        // An unavailable peer must not keep a local socket alive.
      }
    }
    await _clearLink();
    if (attempt != null) {
      await attempt.done.future;
      if (identical(_attempt, attempt)) _attempt = null;
    }
  }

  Future<void> _clearLink() async {
    _heartbeat?.cancel();
    _heartbeat = null;
    _approvalPoll?.cancel();
    _approvalPoll = null;
    _accessRequest = null;
    final closedSub = _closedSub;
    final client = _client;
    final transport = _transport;
    _closedSub = null;
    _client = null;
    _transport = null;
    _engine = null;
    _measuring = null;
    _delivery = null;
    _nsh = null;
    nshOutput = '';
    nshStatus = null;
    _hello = null;
    _access = null;
    _ping = null;
    _confirmedDevMode = null;
    _connected = null;
    await closedSub?.cancel();
    await client?.close();
    await transport?.close();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(disconnect(silent: true));
    super.dispose();
  }
}
