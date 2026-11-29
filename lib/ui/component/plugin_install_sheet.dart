import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../chaos/plugin_sync.dart';
import '../../pack/chaos_plugin_pack.dart';
import '../../pack/official_plugins.dart';
import '../../protocol/cc_client.dart';
import '../../protocol/ops.dart';
import 'feedback_banner.dart';

typedef PluginInstallProgress = ({String label, double? fraction});
typedef PluginInstallChoice = ({
  PluginPack pack,
  OfficialPluginProfile? profile,
  String? disabledReason,
});

class PluginInstallSheet extends StatefulWidget {
  const PluginInstallSheet({
    super.key,
    required this.title,
    required this.plugins,
    required this.unavailableReason,
    required this.canContinue,
    required this.install,
    this.importProblems = const [],
    this.preselect = false,
  });

  final String title;
  final List<PluginInstallChoice> plugins;
  final List<String> importProblems;
  final bool preselect;
  final String? unavailableReason;
  final bool Function() canContinue;
  final Future<ActionFeedback?> Function(
    BuildContext context,
    PluginPack pack,
    ValueChanged<PluginInstallProgress> progress,
  ) install;

  @override
  State<PluginInstallSheet> createState() => _PluginInstallSheetState();
}

class _PluginInstallSheetState extends State<PluginInstallSheet> {
  static const _initialHeightFraction = 0.6;

  final _selected = <PluginPack>{};
  final _results = <PluginPack, ActionFeedback>{};
  List<PluginPack>? _queue;
  PluginPack? _active;
  PluginInstallProgress? _progress;
  bool _running = false;
  bool _stopRequested = false;
  ActionFeedback? _summary;
  double _heightFraction = _initialHeightFraction;

  @override
  void initState() {
    super.initState();
    if (widget.preselect && widget.unavailableReason == null) {
      _selected.addAll([
        for (final plugin in widget.plugins)
          if (plugin.disabledReason == null) plugin.pack,
      ]);
    }
  }

  Future<void> _runQueue() async {
    if (_running || _selected.isEmpty) return;
    final queue = _selected.toList(growable: false);
    setState(() {
      _queue = queue;
      _running = true;
    });
    for (final pack in queue) {
      if (!mounted) return;
      if (_stopRequested || !widget.canContinue()) break;
      setState(() {
        _active = pack;
        _progress = (label: '正在检查手环', fraction: null);
      });
      ActionFeedback result;
      try {
        final installed = await widget.install(context, pack, (progress) {
          if (mounted) setState(() => _progress = progress);
        });
        result = !widget.canContinue()
            ? ActionFeedback.warning('「${pack.name}」连接已断开，请查看安装结果。')
            : installed ?? ActionFeedback.info('已跳过「${pack.name}」。');
      } catch (error) {
        final message = '「${pack.name}」${PluginSync.readableError(error)}';
        result = !widget.canContinue()
            ? ActionFeedback.warning('「${pack.name}」连接已断开，请查看安装结果。')
            : error is CcException && error.status == CcStatus.exist
                ? ActionFeedback.warning(message)
                : ActionFeedback.error(message);
      }
      if (!mounted) return;
      setState(() => _results[pack] = result);
    }
    if (!mounted) return;
    final succeeded =
        _results.values.where((x) => x.kind == FeedbackKind.success).length;
    final failed =
        _results.values.where((x) => x.kind == FeedbackKind.error).length;
    final other = _results.length - succeeded - failed;
    final notStarted = queue.length - _results.length;
    final summary = [
      if (!widget.canContinue()) '连接已断开',
      if (succeeded > 0) '已安装 $succeeded 项',
      if (failed > 0) '失败 $failed 项',
      if (other > 0) '请查看其余 $other 项结果',
      if (notStarted > 0) '未开始 $notStarted 项',
    ].join('，');
    final kind = succeeded == queue.length
        ? FeedbackKind.success
        : failed == queue.length
            ? FeedbackKind.error
            : FeedbackKind.warning;
    setState(() {
      _active = null;
      _progress = null;
      _running = false;
      _summary = ActionFeedback('$summary。', kind);
    });
  }

  void _close() => Navigator.of(context).pop(_summary);

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final handleColor = Theme.of(context).colorScheme.onSurfaceVariant;
    return PopScope<ActionFeedback>(
      canPop: !_running,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxHeight = math.min(screenHeight, constraints.maxHeight);
          if (maxHeight == 0) return const SizedBox.shrink();
          final minHeight = math.min(
            maxHeight,
            math.max(screenHeight * 0.4, math.min(232.0, screenHeight * 0.55)),
          );
          final height =
              (_heightFraction * screenHeight).clamp(minHeight, maxHeight);
          final step = screenHeight * 0.1;

          String heightLabel(double pixels) =>
              '${(pixels / screenHeight * 100).round()}%';

          void resize(double delta) {
            // Use the current fraction so multiple drag events in one frame add up.
            final current =
                (_heightFraction * screenHeight).clamp(minHeight, maxHeight);
            final next = (current + delta).clamp(minHeight, maxHeight);
            if (next == current) return;
            setState(() => _heightFraction = next / screenHeight);
          }

          return SizedBox(
            height: height,
            child: _contents(
              context,
              Semantics(
                container: true,
                label: '调整抽屉高度',
                value: heightLabel(height),
                increasedValue: heightLabel(math.min(height + step, maxHeight)),
                decreasedValue: heightLabel(math.max(height - step, minHeight)),
                onIncrease: height < maxHeight ? () => resize(step) : null,
                onDecrease: height > minHeight ? () => resize(-step) : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onVerticalDragUpdate: (details) => resize(-details.delta.dy),
                  child: SizedBox(
                    width: double.infinity,
                    height: 32,
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: handleColor.withAlpha(130),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _contents(BuildContext context, Widget handle) {
    final theme = Theme.of(context);
    final queue = _queue;
    final selected = _selected.length;
    return Column(
      children: [
        handle,
        Expanded(
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          queue == null ? widget.title : '插件安装队列',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: _running ? null : _close,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  if (_progress case final progress?) ...[
                    LinearProgressIndicator(value: progress.fraction),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${queue!.indexOf(_active!) + 1}/${queue.length} · ${_active!.name}\n${progress.label}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                  Expanded(
                    child: ListView(
                      children: queue == null
                          ? _catalog(theme)
                          : [
                              if (_summary case final summary?)
                                FeedbackBanner(summary),
                              for (final pack in queue) ...[
                                const SizedBox(height: 8),
                                if (_results[pack] case final result?)
                                  FeedbackBanner(result)
                                else
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(pack.name),
                                    subtitle: Text(identical(pack, _active)
                                        ? '处理中'
                                        : _running && !_stopRequested
                                            ? '待安装'
                                            : '未开始'),
                                  ),
                              ],
                            ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: queue == null
                        ? FilledButton(
                            onPressed: selected == 0 ? null : _runQueue,
                            child: Text(
                                selected == 0 ? '安装所选插件' : '安装所选 $selected 项'),
                          )
                        : _running
                            ? OutlinedButton(
                                onPressed: _stopRequested
                                    ? null
                                    : () =>
                                        setState(() => _stopRequested = true),
                                child: Text(
                                    _stopRequested ? '当前项结束后停止' : '完成当前项后停止'),
                              )
                            : FilledButton(
                                onPressed: _close, child: const Text('完成')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _catalog(ThemeData theme) => [
        if (widget.plugins.any((plugin) => plugin.profile != null))
          Text('内存按插件静态数据计，耗电提示按运行方式估计。', style: theme.textTheme.bodySmall),
        if (widget.unavailableReason case final reason?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FeedbackBanner(ActionFeedback.info(reason)),
          ),
        for (final problem in widget.importProblems)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FeedbackBanner(ActionFeedback.warning(problem)),
          ),
        for (final group in OfficialPluginGroup.values.where((group) => widget
            .plugins
            .any((plugin) => plugin.profile?.group == group))) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Text(group.label, style: theme.textTheme.titleSmall),
          ),
          for (final plugin
              in widget.plugins.where((entry) => entry.profile?.group == group))
            _pluginTile(plugin),
        ],
        for (final plugin
            in widget.plugins.where((entry) => entry.profile == null))
          _pluginTile(plugin),
      ];

  Widget _pluginTile(PluginInstallChoice plugin) {
    final (:pack, :profile, :disabledReason) = plugin;
    final enabled = widget.unavailableReason == null && disabledReason == null;
    final details = [
      if (profile != null) ...[
        profile.memoryLabel,
        '${profile.energyUse.label} · ${profile.activity}',
      ],
      if (disabledReason != null) disabledReason,
    ];
    return CheckboxListTile(
      key: ValueKey(pack.id),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: Text('${pack.name} ${pack.versionName}'),
      subtitle: details.isEmpty ? null : Text(details.join('\n')),
      isThreeLine: profile != null,
      value: _selected.contains(pack),
      onChanged: enabled
          ? (checked) => setState(() {
                if (checked == true) {
                  _selected.add(pack);
                } else {
                  _selected.remove(pack);
                }
              })
          : null,
    );
  }
}
