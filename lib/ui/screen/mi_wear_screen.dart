import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../chaos/session.dart';
import '../../chaos/session_scope.dart';
import '../component/app_controls.dart';
import '../component/app_icons.dart';
import '../component/back_chevron.dart';
import '../component/maker_scaffold.dart';
import '../component/paper_card.dart';
import '../component/segmented.dart';

const String miWearNativeInstallMarker = 'Chaos Mi Wear Native Install v1';

/// Extract only an explicitly labelled 16-byte pairing key from a file the
/// user selected. We never search another application's private storage and do
/// not accept arbitrary 32-hex strings, which avoids mistaking a serial or
/// checksum for an AuthKey.
String? extractMiAuthKey(String content) {
  final match = RegExp(
    r'''(?:auth[_-]?key|encrypt[_-]?key|encryptkey)\s*["']?\s*[:=]\s*["']?(?:0x)?([0-9a-f]{32})''',
    caseSensitive: false,
  ).firstMatch(content);
  return match?.group(1)?.toLowerCase();
}

class MiWearScreen extends StatefulWidget {
  const MiWearScreen({super.key});

  @override
  State<MiWearScreen> createState() => _MiWearScreenState();
}

class _MiWearScreenState extends State<MiWearScreen> {
  static const _api = MethodChannel('com.chaosstudio.sync/miwear');
  static const _accountApi = MethodChannel('com.chaosstudio.sync/miaccount');
  static const _oauthClientId = String.fromEnvironment('XIAOMI_CLIENT_ID');
  static const _oauthRedirectUri = String.fromEnvironment(
    'XIAOMI_REDIRECT_URI',
    defaultValue: 'chaosstudio://oauth/xiaomi',
  );
  final _key = TextEditingController();
  BandDevice? _selected;
  int _token = 0;
  String _stage = '';
  String _edition = 'little';
  String? _problem;
  Map<Object?, Object?> _info = {};
  bool _accountAuthorized = false;
  String? _accountMessage;
  bool _accountBusy = false;
  bool get _active => _token != 0;
  bool get _ready => _stage == 'READY';
  bool get _eligible => _ready && _info['eligible'] == true;
  String get _version => _edition == 'little' ? 'Little' : 'Full';

  /// The general ChaosConnect device page intentionally lists every bonded
  /// device. The installer must be narrower because a mouse, phone or speaker
  /// can also expose classic Bluetooth. Model names used by Band 10 Pro and
  /// its Vela siblings are covered here, while unknown devices stay hidden.
  static bool _isMiWearCandidate(String name) {
    final value = name.trim().toLowerCase();
    const markers = <String>[
      'xiaomi',
      '小米手环',
      'mi band',
      'smart band',
      'miwear',
      'm255',
      'p67',
      'n66',
      'o66',
      'band 10',
      'band10',
    ];
    return markers.any(value.contains);
  }

  @override
  void initState() {
    super.initState();
    _api.setMethodCallHandler(_receive);
    _accountApi.setMethodCallHandler(_receiveAccount);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(SessionScope.read(context).scan());
    });
  }

  @override
  void dispose() {
    _api.setMethodCallHandler(null);
    _accountApi.setMethodCallHandler(null);
    _key.clear();
    _key.dispose();
    if (_active) unawaited(_close(_token));
    super.dispose();
  }

  Future<void> _receiveAccount(MethodCall call) async {
    if (!mounted || call.method != 'event') return;
    final event = call.arguments as Map<Object?, Object?>;
    final status = event['status'] as String?;
    setState(() {
      _accountBusy = false;
      if (status == 'AUTHORIZED') {
        _accountAuthorized = true;
        _accountMessage = '小米账号已授权。公开接口不会返回手环 AuthKey，AuthKey 仍需按设备绑定信息验证。';
      } else if (status == 'ERROR') {
        _accountMessage = event['message'] as String? ?? '小米账号授权失败';
      }
    });
  }

  Future<void> _loginXiaomi() async {
    if (_accountBusy) return;
    if (_oauthClientId.isEmpty) {
      setState(
          () => _accountMessage = '当前版本尚未配置 ChaosStudio 的小米应用 ID，暂时无法打开官方登录。');
      return;
    }
    setState(() {
      _accountBusy = true;
      _accountMessage = null;
    });
    try {
      await _accountApi.invokeMethod<void>('login', {
        'clientId': _oauthClientId,
        'redirectUri': _oauthRedirectUri,
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() {
        _accountBusy = false;
        _accountMessage = e.message ?? '无法打开小米账号授权页面';
      });
    }
  }

  Widget _accountSection() {
    final configured = _oauthClientId.isNotEmpty;
    return PaperCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionLabel('小米账号'),
        Text(_accountAuthorized
            ? '已完成官方账号授权'
            : configured
                ? '通过小米官方页面授权健康服务'
                : '官方账号登录尚未配置'),
        const SizedBox(height: 12),
        AppButton(
          style: AppButtonStyle.plain,
          onPressed: !_accountBusy ? _loginXiaomi : null,
          label: Text(_accountBusy ? '等待授权…' : '使用小米账号登录'),
        ),
        if (!configured) ...[
          const SizedBox(height: 8),
          const Text('需要先注册 ChaosStudio 的小米应用 ID。应用不会收集账号密码。'),
        ],
        if (_accountMessage case final message?) ...[
          const SizedBox(height: 8),
          Text(message),
        ],
      ]),
    );
  }

  Future<void> _close(int token) async {
    try {
      await _api.invokeMethod<void>('close', {'token': token});
    } on PlatformException {
      // Activity teardown also closes the owning socket.
    }
  }

  Future<void> _receive(MethodCall call) async {
    if (!mounted || !_active || call.method != 'event') return;
    final event = call.arguments as Map<Object?, Object?>;
    if (event['token'] != _token) return;
    setState(() {
      _info = event;
      _stage = event['stage'] as String;
      if (_stage == 'ERROR' || _stage == 'DONE') {
        _token = 0;
        _problem = event['error'] as String?;
      }
    });
  }

  void _cancel([String? issue]) {
    final old = _token;
    setState(() {
      _stage = '';
      _token = 0;
      _problem = issue;
      _info = {};
    });
    if (old != 0) unawaited(_close(old));
  }

  Future<void> _connect() async {
    final address = _selected?.address;
    if (_active || address == null) return;
    final raw = _key.text.trim().replaceFirst(RegExp(r'^0[xX]'), '');
    if (!RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(raw)) {
      setState(() => _problem = 'AuthKey 应为 32 位十六进制字符');
      return;
    }
    final bytes = Uint8List(16);
    for (int i = 0; i < 16; i++) {
      bytes[i] = int.parse(raw.substring(2 * i, 2 * i + 2), radix: 16);
    }
    FocusScope.of(context).unfocus();
    _key.clear();
    final token = DateTime.now().microsecondsSinceEpoch;
    setState(() {
      _problem = null;
      _stage = 'CONNECT';
      _token = token;
    });
    try {
      await _api.invokeMethod<void>(
          'connect', {'address': address, 'key': bytes, 'token': token});
    } on PlatformException catch (e) {
      if (mounted && token == _token) _cancel(e.message ?? '无法连接小米服务');
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Future<void> _importAuthKey() async {
    if (_accountBusy || _active) return;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['log', 'txt', 'json'],
        withData: true,
        allowMultiple: false,
      );
      if (picked == null || picked.files.isEmpty || !mounted) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        setState(() => _problem = '无法读取所选日志文件');
        return;
      }
      if (bytes.length > 8 * 1024 * 1024) {
        setState(() => _problem = '日志文件过大，请选择导出的设备日志');
        return;
      }
      final key = extractMiAuthKey(utf8.decode(bytes, allowMalformed: true));
      if (key == null) {
        setState(() => _problem = '所选日志没有找到带标签的 AuthKey');
        return;
      }
      setState(() {
        _key.text = key;
        _problem = '已从所选日志提取 AuthKey，仅用于本次连接';
      });
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = '读取日志失败：$error');
    }
  }

  Future<void> _install() async {
    if (!_eligible) return;
    final token = _token;
    final approved = await showAppConfirmation(
        context: context,
        title: '安装 Chaos $_version？',
        message: '将发送到 ${_selected!.name}，同一编号的旧安装器会被替换。',
        action: '确认安装');
    if (approved != true || !mounted || token != _token || !_eligible) return;
    setState(() => _stage = 'CHECK');
    try {
      await _api
          .invokeMethod<void>('install', {'token': token, 'edition': _edition});
    } on PlatformException catch (e) {
      if (mounted && token == _token) _cancel(e.message ?? '安装已停止');
    }
  }

  Widget _pick(ChaosSession session) {
    final busy = session.searching ||
        session.pairing ||
        session.releasing ||
        session.state == LinkState.scanning ||
        session.isConnecting ||
        session.isReady;
    final devices =
        session.devices.where((d) => _isMiWearCandidate(d.name)).toList();
    final peers = session.peers
        .where((p) => _isMiWearCandidate(p.name))
        .where((p) => !p.paired && !devices.any((d) => d.address == p.address))
        .toList();
    final selected = _selected != null && devices.contains(_selected);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _accountSection(),
      PaperCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionLabel('选择手环'),
          if (devices.isEmpty)
            const Text('未发现已配对的小米手环，请先在系统蓝牙中完成配对后重新搜索。')
          else
            for (final d in devices)
              SettingRow(
                  title: d.name,
                  subtitle: d.address,
                  trailing: d == _selected
                      ? const AppIcon(AppIcons.ok, size: 20)
                      : null,
                  onTap: busy
                      ? null
                      : () {
                          if (d != _selected) _key.clear();
                          setState(() {
                            _selected = d;
                            _problem = null;
                          });
                        }),
          for (final peer in peers)
            SettingRow(
                title: peer.name,
                subtitle: peer.address,
                trailing: const Text('配对'),
                onTap: busy
                    ? null
                    : () async {
                        try {
                          final paired = await session.pair(peer);
                          if (!mounted) return;
                          _key.clear();
                          setState(() {
                            _selected = paired
                                ? session.devices.firstWhere(
                                    (d) => d.address == peer.address)
                                : null;
                            _problem = paired ? null : '配对未完成';
                          });
                        } catch (_) {
                          if (mounted) setState(() => _problem = '系统配对失败，请重试');
                        }
                      }),
          AppButton(
              style: AppButtonStyle.plain,
              onPressed: busy ? null : () => session.search(),
              label: Text(session.searching
                  ? '正在搜索…'
                  : session.pairing
                      ? '等待配对…'
                      : '搜索附近设备')),
          if (session.error case final error?) Text(error),
          if (selected) ...[
            const SizedBox(height: 12),
            TextField(
                controller: _key,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                autofillHints: null,
                decoration: const InputDecoration(
                    labelText: 'AuthKey', hintText: '32 位十六进制字符'),
                onSubmitted: busy ? null : (_) => _connect()),
            const SizedBox(height: 12),
            const Text('使用已绑定手环的 AuthKey，仅用于本次连接。'),
            const SizedBox(height: 8),
            AppButton(
              style: AppButtonStyle.plain,
              onPressed: busy ? null : _importAuthKey,
              label: const Text('从已导出的设备日志导入'),
            ),
            const SizedBox(height: 16),
            AppButton(
                onPressed: busy ? null : _connect, label: const Text('验证并连接')),
          ],
        ]),
      ),
    ]);
  }

  Widget _progress() {
    final count = _info['total'] as int? ?? 0;
    final done = _info['sent'] as int? ?? 0;
    final percent = count == 0 ? null : (done / count).clamp(0.0, 1.0);
    final title = switch (_stage) {
      'PROOF' || 'CONFIRM' => '验证 AuthKey',
      'DEVICE' => '读取设备信息',
      'CHECK' => '复核设备和安装器',
      'FACE' || 'MASS' => '等待手环准备',
      'SEND' => '正在传输 $_version · ${((percent ?? 0) * 100).floor()}%',
      'RESULT' => '等待手环确认安装',
      _ => '连接小米服务',
    };
    return PaperCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title),
      const SizedBox(height: 16),
      LinearProgressIndicator(value: _stage == 'SEND' ? percent : null),
    ]));
  }

  String _value(String key) {
    final value = _info[key] as String?;
    return value == null || value.isEmpty ? '未返回' : value;
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return MakerScaffold(
        title: '安装 Chaos',
        navReserve: false,
        leading: BackChevron(onTap: () => Navigator.of(context).maybePop()),
        children: [
          const Offstage(child: Text(miWearNativeInstallMarker)),
          if (_problem case final message?) PaperCard(child: Text(message)),
          if (_stage == 'DONE')
            PaperCard(child: Text('$_version 安装器已送达。请在手环打开 Chaos 表盘完成安装。'))
          else if (!_active)
            _pick(session)
          else if (_ready) ...[
            PaperCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const SectionLabel('手环信息'),
                  SettingRow(title: '型号', subtitle: _value('model')),
                  SettingRow(title: '产品标识', subtitle: _value('product')),
                  SettingRow(title: '固件版本', subtitle: _value('firmware')),
                ])),
            if (!_eligible)
              const PaperCard(
                  child:
                      Text('设备信息不完整或版本不符，已禁止安装。仅支持国行小米手环 10 Pro，固件 3.101.043。'))
            else
              PaperCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    Segmented<String>(
                        value: _edition,
                        items: const {'little': 'Little', 'full': 'Full'},
                        onChanged: (v) => setState(() => _edition = v)),
                    const SizedBox(height: 12),
                    Text(_edition == 'little'
                        ? '仅安装 Core，模块可按需添加'
                        : '包含 Core 和全部官方 Cube 模块'),
                    const SizedBox(height: 18),
                    AppButton(onPressed: _install, label: Text('安装 $_version')),
                  ])),
          ] else
            _progress(),
          if (_active)
            AppButton(
                style: AppButtonStyle.plain,
                onPressed: () => _cancel(),
                label: Text(_ready ? '断开' : '断开连接并停止等待')),
        ]);
  }
}
