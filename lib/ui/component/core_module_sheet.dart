import 'dart:async';

import 'package:flutter/material.dart';

import '../../chaos/core_module_delivery.dart';
import '../../protocol/cc_client.dart';
import '../theme/arcade_palette.dart';
import '../theme/studio_palette.dart';
import 'app_controls.dart';
import 'app_icons.dart';
import 'feedback_banner.dart';
import 'resizable_plugin_drawer.dart';

typedef ModuleProgress = ({String label, double? fraction});
typedef ModuleImport = ({
  List<CoreModuleArtifact> modules,
  List<String> problems
});

class CoreModuleSheet extends StatefulWidget {
  const CoreModuleSheet({
    super.key,
    required this.modules,
    required this.watchIds,
    required this.compatibleIds,
    required this.canContinue,
    required this.status,
    required this.enable,
    required this.disable,
    this.importModules,
    this.batchStatus,
    this.importedIds = const {},
    this.removeImport,
    this.readOnly = false,
  });

  final List<CoreModuleArtifact> modules;
  final Set<String> watchIds;
  final Set<String> compatibleIds;
  final bool Function() canContinue;
  final Future<CoreModuleReply> Function(String id) status;
  final Future<CoreModuleReply> Function(
    CoreModuleArtifact module,
    ValueChanged<ModuleProgress> progress,
  ) enable;
  final Future<CoreModuleReply> Function(String id) disable;
  final Future<ModuleImport?> Function()? importModules;
  final Future<Map<String, CoreModuleState>> Function()? batchStatus;
  final Set<String> importedIds;
  final Future<void> Function(CoreModuleArtifact module)? removeImport;
  final bool readOnly;

  @override
  State<CoreModuleSheet> createState() => _CoreModuleSheetState();
}

class _CoreModuleSheetState extends State<CoreModuleSheet> {
  late final _modules = {
    for (final module in widget.modules) module.id: module
  };
  late final _compatibleIds = {...widget.compatibleIds};
  late final _importedIds = {...widget.importedIds};
  final _selected = <String>{};
  final _results = <String, ActionFeedback>{};
  final _states = <String, CoreModuleState>{};
  final _diagnostics = <String, String>{};
  bool _running = false;
  bool _importing = false;
  bool _stop = false;
  String? _currentModule;
  ModuleProgress? _progress;
  ActionFeedback? _summary;

  List<String> get _visibleIds => widget.readOnly
      ? widget.watchIds.toList()
      : [
          ..._modules.keys,
          for (final id in widget.watchIds)
            if (!_modules.containsKey(id) &&
                (_canDisable(id) ||
                    detachedCubeIds.contains(id) ||
                    _states[id] == CoreModuleState.restartRequired ||
                    _results.containsKey(id)))
              id,
        ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh(widget.watchIds.toList()));
    });
  }

  String _name(String id) {
    if (id == 'file_management') return '文件管理';
    if (id == 'feature_pack') return '功能扩展包';
    if (widget.watchIds.contains(id) && !_compatibleIds.contains(id)) return id;
    return _modules[id]?.name ?? id;
  }

  Future<void> _refresh(List<String> ids) async {
    final batch = widget.batchStatus;
    if (batch == null) return _run(ids);
    if (_running || ids.isEmpty || !widget.canContinue()) return;
    setState(() {
      _running = true;
      _currentModule = null;
      _progress = (label: '正在读取模块状态', fraction: null);
      if (!_importing) _summary = null;
    });
    try {
      final states = await batch();
      if (!mounted || !widget.canContinue()) return;
      setState(() {
        for (final id in ids) {
          final state = states[id] ?? CoreModuleState.statusUnavailable;
          _states[id] = state;
          _results.remove(id);
          if (state != CoreModuleState.active) _diagnostics.remove(id);
          if (!_canEnable(id) && !_canDisable(id)) _selected.remove(id);
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          for (final id in ids) {
            _states[id] = CoreModuleState.statusUnavailable;
            _diagnostics.remove(id);
            _results.remove(id);
            _selected.remove(id);
          }
          _summary =
              ActionFeedback.warning(CoreModuleDelivery.readableError(error));
        });
      }
    } finally {
      if (mounted)
        setState(() {
          _running = false;
          _progress = null;
        });
    }
  }

  Future<void> _forget(CoreModuleArtifact module) async {
    final id = module.id;
    final matchesWatch = _compatibleIds.contains(id);
    final confirmed = await showAppConfirmation(
      context: context,
      title: '移除「${module.name}」',
      message:
          matchesWatch ? '确认手环部署文件已清理，再移除手机保存的模块包。' : '移除手机保存的模块包。以后可重新导入。',
      action: '移除',
      destructive: true,
    );
    if (confirmed != true || !mounted || !widget.canContinue()) return;
    setState(() => _importing = true);
    try {
      await widget.removeImport!(module);
      if (!mounted) return;
      setState(() {
        _modules.remove(id);
        _importedIds.remove(id);
        _compatibleIds.remove(id);
        _selected.remove(id);
        _results.remove(id);
        _summary = ActionFeedback.success('已移除「${module.name}」。');
      });
    } catch (error) {
      if (mounted)
        setState(() => _summary =
            ActionFeedback.warning(CoreModuleDelivery.readableError(error)));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _import() async {
    if (_running ||
        _importing ||
        !widget.canContinue() ||
        widget.importModules == null) return;
    setState(() => _importing = true);
    try {
      final imported = await widget.importModules!();
      if (!mounted || imported == null) return;
      if (!widget.canContinue()) {
        setState(
            () => _summary = const ActionFeedback.warning('连接已断开，请重新连接后导入。'));
        return;
      }
      setState(() {
        _summary = imported.problems.isEmpty
            ? ActionFeedback.success('已导入 ${imported.modules.length} 项。')
            : ActionFeedback.warning([
                if (imported.modules.isNotEmpty)
                  '已导入 ${imported.modules.length} 项。',
                ...imported.problems,
              ].join('\n'));
        for (final module in imported.modules) {
          _selected.remove(module.id);
          _states.remove(module.id);
          _modules[module.id] = module;
          _compatibleIds.add(module.id);
          _importedIds.add(module.id);
        }
      });
      await _refresh(imported.modules.map((module) => module.id).toList());
    } catch (error) {
      if (mounted)
        setState(() => _summary =
            ActionFeedback.warning(CoreModuleDelivery.readableError(error)));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  bool _canEnable(String id) =>
      !widget.readOnly &&
      !detachedCubeIds.contains(id) &&
      _compatibleIds.contains(id) &&
      (_states[id] == CoreModuleState.disabled ||
          _states[id] == CoreModuleState.inactiveWithFiles);

  bool _canDisable(String id) =>
      !widget.readOnly &&
      !detachedCubeIds.contains(id) &&
      (switch (_states[id]) {
        CoreModuleState.active ||
        CoreModuleState.alreadyActive ||
        CoreModuleState.activeCleanupPending ||
        CoreModuleState.stopFailed ||
        CoreModuleState.inactiveWithFiles ||
        CoreModuleState.cleanupPending =>
          true,
        _ => false,
      });

  Future<void> _run(List<String> ids, {bool? enable}) async {
    if (_running ||
        ids.isEmpty ||
        !widget.canContinue() ||
        (widget.readOnly && enable != null)) return;
    setState(() {
      _running = true;
      _stop = false;
      if (enable != null || !_importing) _summary = null;
    });
    var processed = 0;
    var succeeded = 0;
    for (final id in ids) {
      if (!mounted || _stop || !widget.canContinue()) break;
      setState(() {
        _currentModule = '${processed + 1}/${ids.length} · ${_name(id)}';
        _progress =
            (label: enable == false ? '正在停用并清理' : '正在读取手环状态', fraction: null);
        _results.remove(id);
      });
      try {
        final reply = await switch (enable) {
          null => widget.status(id),
          false => widget.disable(id),
          true => widget.enable(_modules[id]!, (progress) {
              if (mounted && widget.canContinue()) {
                setState(() => _progress = progress);
              }
            }),
        };
        if (!mounted || !widget.canContinue()) break;
        final feedback = _feedback(reply.state);
        if (feedback.kind == FeedbackKind.success) succeeded++;
        setState(() {
          _states[id] = reply.state;
          if (reply.preview.isNotEmpty) {
            _diagnostics[id] = reply.preview;
          } else if (reply.state != CoreModuleState.active &&
              reply.state != CoreModuleState.alreadyActive) {
            _diagnostics.remove(id);
          }
          if ((enable != null &&
                  (_modules.containsKey(id) ||
                      reply.state != CoreModuleState.disabled)) ||
              feedback.kind == FeedbackKind.error ||
              feedback.kind == FeedbackKind.warning) {
            _results[id] = feedback;
          }
          if ((!_canEnable(id) && !_canDisable(id)) ||
              (enable != null && feedback.kind == FeedbackKind.success)) {
            _selected.remove(id);
          }
        });
      } catch (error) {
        if (!mounted || !widget.canContinue()) break;
        setState(() {
          _states.remove(id);
          _selected.remove(id);
          _results[id] = switch (error) {
            TimeoutException() ||
            CcRequestTimeout() =>
              const ActionFeedback.warning('手环尚未确认结果，请刷新状态。'),
            _ => ActionFeedback.error(CoreModuleDelivery.readableError(error)),
          };
        });
      }
      processed++;
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _currentModule = null;
      _progress = null;
      if (!widget.canContinue()) {
        _summary = const ActionFeedback.warning('连接已断开，重新连接后可查询模块状态。');
      } else if (enable != null) {
        final action = enable ? '启用' : '停用';
        final remaining = ids.length - processed;
        final parts = [
          if (succeeded > 0) '已$action $succeeded 项',
          if (processed > succeeded) '${processed - succeeded} 项待处理',
          if (remaining > 0) '未开始 $remaining 项',
        ];
        _summary = ActionFeedback(
          '${parts.join('，')}。',
          succeeded == ids.length ? FeedbackKind.success : FeedbackKind.warning,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => ResizablePluginDrawer(
        canClose: !_running && !_importing,
        builder: _contents,
      );

  Widget _contents(BuildContext context, Widget handle) {
    final available = widget.canContinue();
    final enable = _selected.where(_canEnable).toList();
    final disable = _selected.where(_canDisable).toList();
    final theme = Theme.of(context);
    final studio = StudioPalette.isActive(context);
    return Column(
      children: [
        handle,
        Expanded(
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  studio ? 14 : 20, 0, studio ? 14 : 20, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: Text(widget.readOnly ? '模块状态' : 'Core 模块',
                              style: theme.textTheme.titleLarge)),
                      if (!widget.readOnly && widget.importModules != null)
                        IconButton(
                          tooltip: '导入模块包',
                          onPressed: _running || _importing || !available
                              ? null
                              : _import,
                          icon: const AppIcon(Icons.file_open_outlined),
                        ),
                      IconButton(
                        tooltip: '刷新模块状态',
                        onPressed: _running ||
                                _importing ||
                                !available ||
                                widget.watchIds.isEmpty
                            ? null
                            : () => _refresh(widget.watchIds.toList()),
                        icon:
                            AppIcon(studio ? AppIcons.refresh : Icons.refresh),
                      ),
                      AppCloseButton(
                        onPressed: _running || _importing
                            ? null
                            : () => Navigator.of(context).pop(_summary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_progress case final progress?) ...[
                    LinearProgressIndicator(value: progress.fraction),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                          _currentModule == null
                              ? progress.label
                              : '$_currentModule\n${progress.label}',
                          style: theme.textTheme.bodySmall),
                    ),
                  ],
                  Expanded(
                    child: ListView(
                      key: const ValueKey("module-list"),
                      padding: EdgeInsets.zero,
                      children: [
                        if (_summary case final summary?)
                          FeedbackBanner(summary),
                        if (widget.readOnly && widget.watchIds.isEmpty)
                          const ListTile(title: Text('暂无模块')),
                        for (final id in _visibleIds) ...[
                          _tile(id, available),
                          if (_results[id] case final result?)
                            FeedbackBanner(result),
                          if (_diagnostics[id] case final preview?)
                            ExpansionTile(
                              title: const Text('模块诊断'),
                              children: [SelectableText(preview)],
                            ),
                        ],
                      ],
                    ),
                  ),
                  if (!widget.readOnly ||
                      (_running && _currentModule != null)) ...[
                    const SizedBox(height: 10),
                    Divider(height: 1, color: theme.colorScheme.outlineVariant),
                    const SizedBox(height: 14),
                  ],
                  if (_running && _currentModule != null)
                    AppButton(
                      style: AppButtonStyle.secondary,
                      onPressed:
                          _stop ? null : () => setState(() => _stop = true),
                      label: Text(_stop ? '当前项结束后停止' : '完成当前项后停止'),
                    )
                  else if (!widget.readOnly)
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        AppButton(
                          onPressed: available &&
                                  !_running &&
                                  !_importing &&
                                  enable.isNotEmpty
                              ? () => _run(enable, enable: true)
                              : null,
                          label: Text(enable.isEmpty
                              ? '启用所选'
                              : '启用 ${enable.length} 项'),
                        ),
                        AppButton(
                          style: AppButtonStyle.secondary,
                          onPressed: available &&
                                  !_running &&
                                  !_importing &&
                                  disable.isNotEmpty
                              ? () => _run(disable, enable: false)
                              : null,
                          label: Text(disable.isEmpty
                              ? '停用所选'
                              : '停用 ${disable.length} 项'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tile(String id, bool available) {
    final theme = Theme.of(context);
    final studio = StudioPalette.isActive(context);
    final arcade = ArcadePalette.isActive(context);
    final module = _modules[id];
    final approved = widget.watchIds.contains(id);
    final compatible = _compatibleIds.contains(id);
    final state = _states[id];
    final version = approved && !compatible ? null : module?.version;
    if (detachedCubeIds.contains(id)) {
      return ListTile(
        key: ValueKey(id),
        title: Text(_name(id)),
        subtitle: Text('${_statusLabel(state)} · 由手环管理'),
      );
    }
    final description = [
      approved ? _statusLabel(state) : '更新手环或同步器后可用',
      if (!widget.readOnly && approved && !compatible) '手机没有匹配的模块包',
    ].join(' · ');
    final title = Text(version == null || version.isEmpty
        ? _name(id)
        : '${_name(id)} $version');
    final selected = _selected.contains(id);
    final canSelect = !_running &&
        !_importing &&
        available &&
        (_canEnable(id) || _canDisable(id));
    final action = !widget.readOnly && !_running && !_importing && available
        ? _rowAction(id, module, state, compatible)
        : null;
    void select(bool? checked) => setState(() {
          if (checked == true) {
            _selected.add(id);
          } else {
            _selected.remove(id);
          }
        });
    if (studio) {
      return Semantics(
        key: ValueKey(id),
        checked: widget.readOnly ? null : selected,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.12)
                : arcade && theme.brightness == Brightness.light
                    ? theme.colorScheme.surfaceContainerLow
                    : theme.colorScheme.surfaceContainerHigh,
            shape: arcade
                ? ArcadePalette.keyShape.copyWith(
                    side: BorderSide(color: theme.colorScheme.outlineVariant),
                  )
                : StudioPalette.insetShape(StudioPalette.sheetRadius, 14),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              title: title,
              subtitle: Text(description),
              minVerticalPadding: 10,
              leading: widget.readOnly
                  ? null
                  : AppIcon(
                      arcade
                          ? selected
                              ? Icons.check_box
                              : Icons.check_box_outline_blank
                          : selected
                              ? AppIcons.selected
                              : AppIcons.unselected,
                      color: selected && !arcade
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
              trailing: action,
              onTap: canSelect ? () => select(!selected) : null,
            ),
          ),
        ),
      );
    }
    if (widget.readOnly) {
      return ListTile(
          key: ValueKey(id), title: title, subtitle: Text(description));
    }
    return CheckboxListTile(
      key: ValueKey(id),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: title,
      subtitle: Text(description),
      secondary: action,
      value: selected,
      onChanged: canSelect ? select : null,
    );
  }

  Widget? _rowAction(String id, CoreModuleArtifact? module,
      CoreModuleState? state, bool compatible) {
    if (state == CoreModuleState.active && !_diagnostics.containsKey(id)) {
      return IconButton(
        tooltip: '读取模块诊断',
        onPressed: () => _run([id]),
        icon: const AppIcon(Icons.description_outlined),
      );
    }
    if (module != null &&
        _importedIds.contains(id) &&
        widget.removeImport != null &&
        (!compatible || state == CoreModuleState.disabled)) {
      return IconButton(
        tooltip: '移除导入包',
        onPressed: () => _forget(module),
        icon: const AppIcon(Icons.delete_outline),
      );
    }
    return null;
  }

  static String _statusLabel(CoreModuleState? state) => switch (state) {
        CoreModuleState.active ||
        CoreModuleState.alreadyActive ||
        CoreModuleState.activeCleanupPending ||
        CoreModuleState.stopFailed =>
          '已启用',
        CoreModuleState.disabled => '已停用',
        CoreModuleState.working => '处理中',
        CoreModuleState.inactiveWithFiles ||
        CoreModuleState.cleanupPending =>
          '已停用 · 待清理文件',
        CoreModuleState.restartRequired => '需要重启恢复',
        _ => '状态待确认',
      };

  static ActionFeedback _feedback(CoreModuleState state) => switch (state) {
        CoreModuleState.working => const ActionFeedback.info('手环正在处理模块。'),
        CoreModuleState.active ||
        CoreModuleState.alreadyActive =>
          const ActionFeedback.success('已启用。'),
        CoreModuleState.disabled =>
          const ActionFeedback.success('已停用，部署文件已清理。'),
        CoreModuleState.inactiveWithFiles ||
        CoreModuleState.cleanupPending =>
          const ActionFeedback.warning('已停用，仍有文件占用存储。可再次停用以清理。'),
        CoreModuleState.activeCleanupPending =>
          const ActionFeedback.warning('模块已启用，临时投递文件待清理。'),
        CoreModuleState.stopFailed =>
          const ActionFeedback.error('手环未完成停用，模块仍在运行。'),
        CoreModuleState.restartRequired =>
          const ActionFeedback.warning('模块需要重启手环才能恢复。'),
        CoreModuleState.deliveryRequired =>
          const ActionFeedback.warning('手环需要重新接收模块文件。'),
        CoreModuleState.unverified => const ActionFeedback.error('手环校验模块文件失败。'),
        CoreModuleState.deliveryFailed ||
        CoreModuleState.deploymentFailed =>
          const ActionFeedback.error('写入手环失败，请检查连接和手环存储空间。'),
        CoreModuleState.loadFailed ||
        CoreModuleState.activationFailed =>
          const ActionFeedback.error('手环加载或激活模块失败。'),
        CoreModuleState.statusUnavailable =>
          const ActionFeedback.warning('手环暂时无法读取模块状态。'),
      };
}
