import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../chaos/core_module_delivery.dart';
import '../../chaos/delivery.dart';
import '../../chaos/file_engine.dart';
import '../../chaos/session.dart';
import '../../chaos/session_scope.dart';
import '../../chaos/spp_transport.dart' show SppPeer;
import '../../protocol/cc_client.dart';
import '../../protocol/ops.dart';
import '../component/app_icons.dart';
import '../component/app_controls.dart';
import '../component/feedback_banner.dart';
import '../component/link_pulse.dart';
import '../component/maker_route.dart';
import '../theme/arcade_palette.dart';
import '../theme/studio_palette.dart';
import '../theme/motion.dart';
import '../../project/project_store.dart';
import '../../chaos/beauty_sync.dart';
import '../../pack/official_core_modules.dart';
import '../../pack/imported_core_module.dart';
import '../component/core_module_sheet.dart';
import 'files_screen.dart';
import 'nsh_screen.dart';
import '../component/maker_scaffold.dart';
import '../component/paper_card.dart';
import '../theme/tone.dart';

/// 设备页: 配对 -> 连接 -> 握手 -> 权限 -> 文件浏览 -> NSH。
///
/// 真机通信的每一步在页面上都有可见反馈, 因为 SPP 出问题(配对丢了、能力位不够、
/// 权限位没开)在别处完全看不出来 —— 表现只是“投递失败”。
class DeviceScreen extends StatefulWidget {
  const DeviceScreen({super.key});

  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

enum _DeviceAction { link, files, install, modules, nsh }

class _DeviceScreenState extends State<DeviceScreen> {

  /// 会话归应用外壳所有 —— 切到别的页再回来链路还在, 不必重新握手。
  late final ChaosSession _session;
  FileEngine? _readyEngine;
  Object? _operation;
  final _notes = <_DeviceAction, ActionFeedback>{};
  final _progress = <_DeviceAction, ({double? fraction, String label})>{};
  bool get _busy => _operation != null;
  bool get _ready => _readyEngine != null;
  /// 这一次进页面后有没有真的搜过。用来区分"还没搜"和"搜了但附近没有"。
  bool _searched = false;


  @override
  void initState() {
    super.initState();
    _session = SessionScope.read(context);
    _readyEngine = _activeEngine;
    _session.addListener(_onSession);
    // 只在还没连上时扫一次: 断开重进页面不该把已连的链路打断。
    // 必须推迟到首帧之后 —— scan() 会立刻 notifyListeners, 而 initState 处于
    // build 阶段, 当场通知会让 SessionScope 在构建中标记为需要重建并断言失败。
    if (_session.state == LinkState.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_session.releasing && _session.state == LinkState.idle) {
          unawaited(_session.scan());
        }
      });
    }
  }

  FileEngine? get _activeEngine =>
      _session.isReady && !_session.releasing ? _session.engine : null;

  void _onSession() {
    if (!mounted) return;
    final engine = _activeEngine;
    final lostLink = _ready && !identical(_readyEngine, engine);
    setState(() {
      _readyEngine = engine;
      if (lostLink) {
        // 旧连接的 Future 可能还没结束，不能让它改下一条连接的界面。
        _operation = null;
        _notes.clear();
        _progress.clear();
      }
    });
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    super.dispose();
  }

  Future<void> _guard(
    Future<void> Function(bool Function() current) job, {
    _DeviceAction action = _DeviceAction.link,
  }) async {
    if (_busy || _session.releasing) return;
    final operation = Object();
    bool current() => mounted && identical(_operation, operation);
    setState(() {
      _operation = operation;
      _notes.remove(action);
    });
    try {
      await job(current);
    } catch (e) {
      if (current()) {
        final message = switch (action) {
          _DeviceAction.modules => CoreModuleDelivery.readableError(e),
          _DeviceAction.install => BeautySync.readableError(e),
          _ => _actionError(e),
        };
        setState(() => _notes[action] = ActionFeedback.error(message));
      }
    } finally {
      if (current()) setState(() {
        _operation = null;
        _progress.remove(action);
      });
    }
  }

  static String _actionError(Object error) => switch (error) {
    CcRequestTimeout(op: CcOp.list) => '手环未回复目录读取。若仍显示已连接，可点「刷新」重试。',
    CcException(op: CcOp.nshOpen, status: CcStatus.busy) =>
      '手环终端正忙，蓝牙仍已连接。请关闭其他终端会话，或稍后再试。',
    _ => error.toString().replaceFirst('Bad state: ', ''),
  };

  Future<void> _connect(BandDevice device) =>
      _guard((_) => _session.connect(device));

  @override
  Widget build(BuildContext context) {
    final PageTone tone = ToneScope.of(context);
    return MakerScaffold(
      title: '设备',
      actions: <Widget>[
        if (_ready)
          IconButton(
            tooltip: '断开',
            onPressed: _busy ? null : () => _guard((_) => _session.disconnect()),
            icon: const AppIcon(AppIcons.unlinked),
          ),
      ],
      children: <Widget>[
        if (_session.error case final error?) FeedbackBanner(ActionFeedback.error(error)),
        _linkCard(tone),
        if (_notes[_DeviceAction.link] case final note?) FeedbackBanner(note),
        if (_ready) ...<Widget>[
          _helloCard(tone),
          _accessCard(tone),
          _filesCard(tone),
          _installCard(tone),
        ],
        _moduleCard(tone),
        if (_ready) _nshCard(tone),
      ],
    );
  }

  Widget _linkCard(PageTone tone) {
    final bool ready = _ready;
    final bool searching = _session.searching;
    final bool releasing = _session.releasing;
    final bool locked = _busy || searching || releasing || _session.isConnecting ||
        _session.state == LinkState.scanning;
    final BandDevice? reconnect = _session.state == LinkState.failed
        ? _session.reconnectDevice
        : null;
    final bool canCancel = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows && _session.isConnecting;
    final studio = StudioPalette.isActive(context);
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              LinkPulse(
                active: ready,
                busy: _session.isConnecting || searching || releasing,
                size: 58,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    AnimatedSwitcher(
                      duration: animationsEnabled(context)
                          ? Duration(milliseconds: StudioPalette.isActive(context) ? 150 : 260)
                          : Duration.zero,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: StudioPalette.isActive(context) ? child : SlideTransition(
                          position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(anim),
                          child: child,
                        ),
                      ),
                      child: Text(
                        (ready ? _session.connected?.name : reconnect?.name) ?? '已配对的手环',
                        key: ValueKey<String>(
                          (ready ? _session.connected?.address : reconnect?.address) ?? 'none',
                        ),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _StatusBadge(
                      label: ready
                          ? '已连接'
                          : releasing
                              ? '正在释放旧连接…'
                              : _session.canceling
                                  ? '正在取消…'
                                  : searching
                                      ? '正在搜索…'
                                      : switch (_session.state) {
                                          LinkState.scanning => '正在读取配对设备…',
                                          LinkState.connecting => '正在连接…',
                                          LinkState.handshaking => '等待手环确认…',
                                          LinkState.failed => '未连接',
                                          _ => _session.adapter == 'on' ? '待连接' : '蓝牙不可用',
                                        },
                      color: ready
                          ? const Color(0xFF30A46C)
                          : _session.state == LinkState.failed
                              ? const Color(0xFFB3261E)
                              : tone.deep,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (canCancel)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                style: AppButtonStyle.plain,
                onPressed: _session.canceling ? null : () => unawaited(_session.disconnect()),
                label: const Text('取消连接'),
              ),
            ),
          if (reconnect != null)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                onPressed: locked ? null : () => _connect(reconnect),
                icon: const AppIcon(AppIcons.refresh, size: 18),
                label: const Text('重连'),
              ),
            ),
          if (!ready && _session.devices.isEmpty && !searching)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(style: AppButtonStyle.plain,
                onPressed: locked ? null : () => _guard((_) => _session.scan()),
                icon: const AppIcon(AppIcons.refresh, size: 18),
                label: Text(_session.adapter == 'on' ? '重新读取已配对' : '检查蓝牙'),
              ),
            ),
          if (studio && _session.devices.isNotEmpty) ...[
            const SizedBox(height: 8),
            const SectionLabel('已配对设备'),
          ],
          for (final (index, d) in _session.devices.indexed) ...[
            if (studio && index > 0) const Divider(indent: 32),
            SettingRow(
              leading: studio ? AppIcon(AppIcons.device, size: 20, color: tone.accent) : null,
              title: d.name,
              subtitle: d.address,
              onTap: locked || ready ? null : () => _connect(d),
              trailing: ready && _session.connected?.address == d.address
                  ? const AppIcon(AppIcons.ok, size: 20)
                  : const AppIcon(AppIcons.linked, size: 20),
            ),
          ],
          if (!ready) ...<Widget>[
            const SizedBox(height: 6),
            _searchBlock(tone, searching: searching, locked: locked),
          ],
        ],
      ),
    );
  }

  /// 主动搜索那一块。与上面的"已配对"列表分开: 上面是历史, 这里是此刻空气里
  /// 有什么。搜一次要十几秒, 所以按钮和进度条都得说清楚现在在干嘛。
  Widget _searchBlock(PageTone tone, {required bool searching, required bool locked}) {
    // 已配对的设备在上面的列表里已经有了, 这里只列新的, 免得同一台手环出现两次。
    final Set<String> known = <String>{
      for (final BandDevice d in _session.devices) d.address,
    };
    final List<SppPeer> fresh = <SppPeer>[
      for (final SppPeer p in _session.peers)
        if (!p.paired && !known.contains(p.address)) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Divider(height: 22, color: tone.muted.withValues(alpha: 0.18)),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                searching ? '正在搜索附近的设备…' : '附近的设备',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (searching)
              const AppActivityIndicator(size: 16),
          ],
        ),
        if (searching)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '请在手环的 ChaosConnect 中点「发起蓝牙配对」。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted),
            ),
          ),
        if (!searching && _searched && fresh.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '附近没有搜到新设备。请确认手环停在配对页。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted),
            ),
          ),
        for (final SppPeer p in fresh)
          SettingRow(
            leading: AppIcon(AppIcons.device, size: 20, color: tone.muted),
            title: p.name.isEmpty ? p.address : p.name,
            subtitle: p.name.isEmpty ? '未配对' : p.address + ' · 未配对',
            trailing: locked
                ? null
                : AppButton(
                    style: AppButtonStyle.plain,
                    onPressed: () => _guard((current) async {
                      final bool ok = await _session.pair(p);
                      if (!ok && current()) {
                        setState(() => _notes[_DeviceAction.link] = const ActionFeedback.info(
                          '请在系统蓝牙设置中完成配对，然后回到同步器连接。',
                        ));
                      }
                    }),
                    label: const Text('配对'),
                  ),
          ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(style: AppButtonStyle.plain,
            onPressed: locked
                ? null
                : () async {
                    if (_session.releasing) return;
                    setState(() => _notes.remove(_DeviceAction.link));
                    await _session.search();
                    if (mounted) setState(() => _searched = true);
                  },
            icon: const AppIcon(AppIcons.search, size: 18),
            label: Text(_searched ? '再搜一次' : '搜索附近设备'),
          ),
        ),
        if (_session.adapter != 'on')
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '蓝牙没打开的时候搜不到任何东西。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted),
            ),
          ),
      ],
    );
  }

  Widget _helloCard(PageTone tone) {
    final CcHello? h = _session.hello;
    if (h == null) return const SizedBox.shrink();
    final List<String> caps = <String>[
      if (h.hasRmdir) '递归删除',
      if (h.hasDelivery) '投递包',
      if (h.hasNsH) 'NSH',
      if (h.androidCarrier) 'Android 载波',
      if (h.devMode) '开发者模式',
    ];
    return PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SectionLabel('握手'),
            Text(
              '协议 v${h.version} · 能力 ${caps.isEmpty ? '无' : caps.join(' / ')}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted),
            ),
            if (!h.androidCarrier)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '模块版本太旧: 传文件还行, NSH 和投递包用不了。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted),
                ),
              ),
          ],
        ),
    );
  }

  Widget _accessCard(PageTone tone) {
    final CcAccess? a = _session.access;
    return PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SectionLabel('权限'),
            SettingRow(
              title: '读取文件',
              subtitle: _permSub(a, CcPerm.read),
              trailing: _permIcon(a, CcPerm.read),
            ),
            SettingRow(
              title: '写入 / 投递',
              subtitle: _permSub(a, CcPerm.write),
              trailing: _permIcon(a, CcPerm.write),
            ),
            SettingRow(
              title: '删除与重命名',
              subtitle: _permSub(a, CcPerm.deleteRename),
              trailing: _permIcon(a, CcPerm.deleteRename),
            ),
            SettingRow(
              title: 'NSH 终端',
              subtitle: _permSub(a, CcPerm.nsh),
              trailing: _permIcon(a, CcPerm.nsh),
            ),
            SettingRow(
              title: '开发者模式',
              subtitle: a == null ? '未知' : (a.allows(CcPerm.devMode) ? '已开启' : '已关闭'),
              trailing: AppSwitch(
                value: a?.allows(CcPerm.devMode) ?? false,
                onChanged: _busy || a == null ? null : (v) => _guard((_) => _session.setDevMode(v)),
              ),
            ),
            if (a != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '策略 ${_policyName(a.policy)} · 判定 ${a.authName} · 载波 ${a.android ? 'Android' : '文件桥'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(style: AppButtonStyle.plain,
                onPressed: _busy ? null : () => _guard((_) => _session.refreshAccess()),
                icon: const AppIcon(AppIcons.refresh, size: 17),
                label: const Text('刷新权限'),
              ),
            ),
          ],
        ),
    );
  }

  String _policyName(int policy) => switch (policy) {
        CcPolicy.allow => '允许',
        CcPolicy.deny => '拒绝',
        _ => '询问',
      };

  String _permSub(CcAccess? a, int bit) {
    if (a == null) return '设备没有返回权限表(旧模块)';
    return a.allows(bit) ? '已授予' : '未授予 —— 在手环的 Chaos 应用里开';
  }

  Widget _permIcon(CcAccess? a, int bit) {
    final bool on = a?.allows(bit) ?? false;
    return AppIcon(
      on ? AppIcons.ok : AppIcons.clear,
      size: 20,
      color: on ? const Color(0xFF30A46C) : Colors.grey,
    );
  }

  Widget _filesCard(PageTone tone) {
    final CcAccess? a = _session.access;
    final bool canRead = a?.allows(CcPerm.read) ?? false;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionLabel('文件'),
          const SizedBox(height: 2),
          if (!canRead)
            Text(
              '请在手环的 ChaosConnect 中授予读取权限。',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: tone.muted),
            ),
          if (_notes[_DeviceAction.files] case final note?)
            Padding(padding: const EdgeInsets.only(top: 10), child: FeedbackBanner(note)),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(style: AppButtonStyle.tinted,
              onPressed: !canRead || _busy ? null : _openFiles,
              icon: const AppIcon(AppIcons.folder, size: 18),
              label: const Text('打开文件管理'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openFiles() async {
    final session = _session;
    final project = ProjectScope.read(context);
    final tone = TonePalette.device(context);
    await Navigator.of(context).push(
      makerRoute(context,
        label: '文件',
        page: const FilesScreen(),
        tone: (_) => tone,
        session: session,
        project: project,
      ),
    );
  }

  /// 安装资源包: 直接选一份 .chp 同步过去。
  ///
  /// 制作页也能同步, 但"从别处拿到一个美化包, 想装上"是更常见的场景, 那时
  /// 用户手上没有工程, 只有一个文件。这里走同一条安装通道, 不重复实现。
  Widget _installCard(PageTone tone) {
    final CcHello? h = _session.hello;
    final bool supported = h?.hasDelivery == true && h?.androidCarrier == true;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionLabel('安装资源包'),
          const SizedBox(height: 2),
          if (!supported)
            Text(
              '当前固件需通过 .bin 表盘投递。',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: tone.muted),
            ),
          if (_notes[_DeviceAction.install] case final note?)
            Padding(padding: const EdgeInsets.only(top: 10), child: FeedbackBanner(note)),
          _operationProgress(_DeviceAction.install),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(style: AppButtonStyle.tinted,
              onPressed: !supported || _busy ? null : _installPack,
              icon: const AppIcon(AppIcons.build, size: 18),
              label: const Text('选择美化包'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _installPack() => _guard((current) async {
    final selected = await BeautySync.pick();
    if (selected == null || !current()) return;
    final pack = selected.pack;
    _setProgress(_DeviceAction.install, '正在检查手环');
    await BeautySync.send(
      _session,
      pack,
      onState: (ticket) {
        if (current()) _deliveryStatus(_DeviceAction.install, ticket);
      },
      onProgress: (sent, total) {
        if (current()) _deliveryBytes(_DeviceAction.install, sent, total);
      },
    );
    if (current()) {
      setState(() => _notes[_DeviceAction.install] = ActionFeedback.success(
          '已安装「${pack.name}」。在手环的字体或图标列表中选择。'));
    }
  }, action: _DeviceAction.install);

  void _setProgress(_DeviceAction action, String label, [double? fraction]) {
    setState(() => _progress[action] = (fraction: fraction, label: label));
  }

  static ModuleProgress? _deliveryStateProgress(DeliveryTicket ticket) =>
      switch (ticket.state) {
        DeliveryState.awaitingConsent =>
          (label: '请在手环上确认安装', fraction: null),
        DeliveryState.allowed => (label: '准备传输', fraction: 0),
        DeliveryState.transferring => _bytesProgress(ticket.done, ticket.total),
        _ => null,
      };

  static ModuleProgress? _bytesProgress(int sent, int total) {
    if (total <= 0) return null;
    final fraction = (sent / total).clamp(0.0, 1.0);
    final label = sent >= total
        ? '手环正在校验并安装'
        : '正在传输 ${(fraction * 100).floor()}%';
    return (label: label, fraction: fraction);
  }

  void _deliveryStatus(_DeviceAction action, DeliveryTicket ticket) {
    if (_deliveryStateProgress(ticket) case final progress?) {
      _setProgress(action, progress.label, progress.fraction);
    }
  }

  void _deliveryBytes(_DeviceAction action, int sent, int total) {
    if (_bytesProgress(sent, total) case final progress?) {
      _setProgress(action, progress.label, progress.fraction);
    }
  }

  Widget _operationProgress(_DeviceAction action) {
    final progress = _progress[action];
    if (progress == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: progress.fraction),
          const SizedBox(height: 6),
          Text(progress.label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _moduleCard(PageTone tone) => PaperCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Core 模块'),
        if (_notes[_DeviceAction.modules] case final note?)
          Padding(padding: const EdgeInsets.only(top: 10), child: FeedbackBanner(note)),
        _operationProgress(_DeviceAction.modules),
        const SizedBox(height: 12),
        AppButton(style: AppButtonStyle.tinted,
          onPressed: _busy || !_ready ? null : _manageCoreModules,
          icon: const AppIcon(AppIcons.download, size: 18),
          label: const Text('管理模块'),
        ),
      ],
    ),
  );

  Future<void> _manageCoreModules() => _guard((current) async {
    final delivery = _session.coreModuleDelivery;
    if (delivery == null) return;
    bool connected() =>
        current() && identical(delivery, _session.coreModuleDelivery);
    await _session.refreshAccess();
    if (!connected()) return;
    final access = _session.access;
    if (access == null || !access.allows(CcPerm.read)) {
      setState(() {
        _notes[_DeviceAction.modules] = ActionFeedback.info(
          access?.authState == 3 || access?.authState == 4
              ? '请重新连接，并在手环上授权。'
              : '请在手环上确认本次连接。',
        );
      });
      return;
    }
    final readOnly = !access.allows(CcPerm.write | CcPerm.deleteRename);
    _setProgress(_DeviceAction.modules, '正在检查 Core 模块');
    final watch = await delivery.watchCatalog(readOnly: readOnly);
    if (!connected()) return;
    final catalog = await OfficialCoreModules.load(watch);
    final store = await ImportedModuleStore.open();
    final imports = {
      for (final pack in await store.load())
        if (pack.artifact.cube == (watch?.cube ?? false) &&
            pack.artifact.target == (watch?.target ?? coreModuleTarget) &&
            !catalog.containsKey(pack.artifact.id)) pack.artifact.id: pack,
    };
    final modules = [...catalog.values, ...imports.values.map((pack) => pack.artifact)];
    if (!mounted || !connected()) return;
    setState(() => _progress.remove(_DeviceAction.modules));
    final summary = await showModalBottomSheet<ActionFeedback>(
      context: context,
      sheetAnimationStyle: sheetAnimationStyle(context),
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      showDragHandle: false,
      builder: (_) => CoreModuleSheet(
        modules: modules,
        readOnly: readOnly,
        watchIds: watch?.moduleIds.toSet() ?? const {},
        compatibleIds: {for (final module in modules) if (watch?.approves(module) == true) module.id},
        batchStatus: watch?.supportsBatchStatus == true ? delivery.statuses : null,
        importedIds: imports.keys.toSet(),
        removeImport: (module) async {
          if (watch?.approves(module) == true) {
            final reply = await delivery.disable(module.id);
            if (reply.state != CoreModuleState.disabled) {
              throw StateError('手环尚未确认清理，手机已保留模块包。');
            }
          }
          await store.remove(module);
          imports.remove(module.id);
        },
        importModules: watch == null ? null : () async {
          final picked = await FilePicker.platform.pickFiles(allowMultiple: true, withReadStream: true);
          if (picked == null || !connected()) return null;
          final approved = <CoreModuleArtifact>[];
          final problems = <String>[];
          for (final file in picked.files) {
            if (!connected()) break;
            try {
              final source = file.readStream ?? (file.path == null ? null : File(file.path!).openRead());
              if (source == null) throw const FormatException('无法读取文件。');
              final pack = await ImportedCoreModule.read(source);
              final module = pack.artifact;
              if (!connected()) break;
              if (catalog.containsKey(module.id) || !watch.approves(module)) {
                throw const FormatException('手环未批准此模块包，请核对 Core 版本和包摘要。');
              }
              if (approved.any((entry) => entry.id == module.id)) continue;
              await store.save(pack);
              imports[module.id] = pack;
              approved.add(module);
            } catch (error) {
              problems.add('${file.name} · ${CoreModuleDelivery.readableError(error)}');
            }
          }
          return (modules: approved, problems: problems);
        },
        canContinue: connected,
        status: delivery.status,
        disable: delivery.disable,
        enable: (module, progress) async {
          final bytes = imports[module.id]?.image() ?? await OfficialCoreModules.readImage(module);
          if (!connected()) throw StateError('连接已断开。');
          return delivery.enable(module, bytes, onProgress: (done, total) {
              if (done == total) {
                progress((label: '等待手环校验并启用', fraction: null));
              } else if (_bytesProgress(done, total) case final transfer?) {
                progress(transfer);
              }
          });
        },
      ),
    );
    if (summary != null && connected()) {
      setState(() => _notes[_DeviceAction.modules] = summary);
    }
  }, action: _DeviceAction.modules);

  Widget _nshCard(PageTone tone) {
    final bool hasNsh = _session.access?.allows(CcPerm.nsh) ?? false;
    final NshStatus? status = _session.nshStatus;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionLabel('NSH 终端'),
          const SizedBox(height: 2),
          if (!hasNsh || status?.running == true)
            Text(
              hasNsh ? '会话运行中' : '请在手环上授予 NSH 权限。',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: tone.muted),
            ),
          if (_notes[_DeviceAction.nsh] case final note?)
            Padding(padding: const EdgeInsets.only(top: 10), child: FeedbackBanner(note)),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(style: AppButtonStyle.tinted,
              onPressed: !hasNsh || _busy ? null : _openTerminal,
              icon: const AppIcon(AppIcons.forward, size: 18),
              label: const Text('打开终端'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openTerminal() async {
    final NavigatorState nav = Navigator.of(context);
    final session = _session;
    final project = ProjectScope.read(context);
    final tone = TonePalette.device(context);
    nav.push(
      makerRoute(context,
        label: '终端',
        page: const NshScreen(),
        tone: (_) => tone,
        session: session,
        project: project,
      ),
    );
  }

}

/// 链路阶段的小胶囊。颜色只承担"通/没通"，文字负责说清在哪一步，
/// 免得用户把"正在接通"和"已握手"看成同一个状态。
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final motion = animationsEnabled(context);
    final studio = StudioPalette.isActive(context);
    final arcade = ArcadePalette.isActive(context);
    return AnimatedContainer(
      duration: motion && !studio ? const Duration(milliseconds: 240) : Duration.zero,
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: arcade ? ArcadePalette.cabinet : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(arcade ? 4 : 999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 6),
          AnimatedSwitcher(
            duration: motion ? Duration(milliseconds: studio ? 150 : 200) : Duration.zero,
            child: Text(
              label,
              key: ValueKey<String>(label),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: arcade ? ArcadePalette.ivory : color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
