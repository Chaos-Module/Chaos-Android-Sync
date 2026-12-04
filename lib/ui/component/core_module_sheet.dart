import 'dart:async';

import 'package:flutter/material.dart';

import '../../chaos/core_module_delivery.dart';
import '../../protocol/cc_client.dart';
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
    required this.compatibleIds,
    required this.canContinue,
    required this.status,
    required this.change,
    this.importModules,
    this.batchStatus,
    this.importedIds = const {},
    this.removeImport,
  });

  final List<CoreModuleArtifact> modules;
  final Set<String> compatibleIds;
  final bool Function() canContinue;
  final Future<CoreModuleReply> Function(CoreModuleArtifact module) status;
  final Future<CoreModuleReply> Function(
    CoreModuleArtifact module,
    bool enable,
    ValueChanged<ModuleProgress> progress,
  ) change;
  final Future<ModuleImport?> Function()? importModules;
  final Future<Map<String, CoreModuleState>> Function()? batchStatus;
  final Set<String> importedIds;
  final Future<void> Function(CoreModuleArtifact module)? removeImport;

  @override
  State<CoreModuleSheet> createState() => _CoreModuleSheetState();
}

class _CoreModuleSheetState extends State<CoreModuleSheet> {
  late final _modules = {
    for (final module in widget.modules) module.id: module
  };
  late final _allowedIds = {...widget.compatibleIds};
  late final _importedIds = {...widget.importedIds};
  final _selected = <CoreModuleArtifact>{};
  final _results = <String, ActionFeedback>{};
  final _states = <String, CoreModuleState>{};
  final _diagnostics = <String, String>{};
  bool _running = false;
  bool _importing = false;
  bool _stop = false;
  String? _currentModule;
  ModuleProgress? _progress;
  ActionFeedback? _summary;

  List<CoreModuleArtifact> get _compatible => [
        for (final module in _modules.values)
          if (_allowedIds.contains(module.id)) module,
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh(_compatible));
    });
  }

  static String _name(CoreModuleArtifact module) =>
      module.id == 'file_management' ? '文件管理' : module.name;

  Future<void> _refresh(List<CoreModuleArtifact> modules) async {
    final batch = widget.batchStatus;
    if (batch == null) return _run(modules);
    if (_running || modules.isEmpty || !widget.canContinue()) return;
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
        for (final module in modules) {
          final state = states[module.id] ?? CoreModuleState.statusUnavailable;
          _states[module.id] = state;
          _results.remove(module.id);
          if (state != CoreModuleState.active) _diagnostics.remove(module.id);
          if (!_canEnable(module) && !_canDisable(module))
            _selected.remove(module);
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          for (final module in modules) {
            _states[module.id] = CoreModuleState.statusUnavailable;
            _diagnostics.remove(module.id);
            _results.remove(module.id);
            _selected.remove(module);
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('移除「${_name(module)}」'),
        content: const Text('清理手环部署文件并移除手机保存的模块包。以后可重新导入。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: const Text('移除')),
        ],
      ),
    );
    if (confirmed != true || !mounted || !widget.canContinue()) return;
    setState(() => _importing = true);
    try {
      await widget.removeImport!(module);
      if (!mounted) return;
      setState(() {
        _modules.remove(module.id);
        _importedIds.remove(module.id);
        _allowedIds.remove(module.id);
        _selected.remove(module);
        _states.remove(module.id);
        _diagnostics.remove(module.id);
        _results.remove(module.id);
        _summary = ActionFeedback.success('已移除「${_name(module)}」。');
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
          _selected.remove(_modules[module.id]);
          _states.remove(module.id);
          _modules[module.id] = module;
          _allowedIds.add(module.id);
          _importedIds.add(module.id);
        }
      });
      await _refresh(imported.modules);
    } catch (error) {
      if (mounted)
        setState(() => _summary =
            ActionFeedback.warning(CoreModuleDelivery.readableError(error)));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  bool _canEnable(CoreModuleArtifact module) => switch (_states[module.id]) {
        CoreModuleState.disabled ||
        CoreModuleState.inactiveWithFiles ||
        CoreModuleState.cleanupPending =>
          true,
        _ => false,
      };

  bool _canDisable(CoreModuleArtifact module) => switch (_states[module.id]) {
        CoreModuleState.active ||
        CoreModuleState.alreadyActive ||
        CoreModuleState.activeCleanupPending ||
        CoreModuleState.stopFailed ||
        CoreModuleState.inactiveWithFiles ||
        CoreModuleState.cleanupPending =>
          true,
        _ => false,
      };

  Future<void> _run(List<CoreModuleArtifact> modules, {bool? enable}) async {
    if (_running || modules.isEmpty || !widget.canContinue()) return;
    setState(() {
      _running = true;
      _stop = false;
      if (enable != null || !_importing) _summary = null;
    });
    var processed = 0;
    var succeeded = 0;
    for (final module in modules) {
      if (!mounted || _stop || !widget.canContinue()) break;
      setState(() {
        _currentModule =
            '${processed + 1}/${modules.length} · ${_name(module)}';
        _progress =
            (label: enable == false ? '正在停用并清理' : '正在读取手环状态', fraction: null);
        _results.remove(module.id);
      });
      try {
        final reply = enable == null
            ? await widget.status(module)
            : await widget.change(module, enable, (progress) {
                if (mounted && widget.canContinue()) {
                  setState(() => _progress = progress);
                }
              });
        if (!mounted || !widget.canContinue()) break;
        final feedback = _feedback(reply.state);
        if (feedback.kind == FeedbackKind.success) succeeded++;
        setState(() {
          _states[module.id] = reply.state;
          if (reply.preview.isNotEmpty) {
            _diagnostics[module.id] = reply.preview;
          } else if (reply.state != CoreModuleState.active &&
              reply.state != CoreModuleState.alreadyActive) {
            _diagnostics.remove(module.id);
          }
          if (enable != null ||
              feedback.kind == FeedbackKind.error ||
              feedback.kind == FeedbackKind.warning) {
            _results[module.id] = feedback;
          }
          if ((!_canEnable(module) && !_canDisable(module)) ||
              (enable != null && feedback.kind == FeedbackKind.success)) {
            _selected.remove(module);
          }
        });
      } catch (error) {
        if (!mounted || !widget.canContinue()) break;
        setState(() {
          _states.remove(module.id);
          _selected.remove(module);
          _results[module.id] = switch (error) {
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
        final remaining = modules.length - processed;
        final parts = [
          if (succeeded > 0) '已$action $succeeded 项',
          if (processed > succeeded) '${processed - succeeded} 项待处理',
          if (remaining > 0) '未开始 $remaining 项',
        ];
        _summary = ActionFeedback(
          '${parts.join('，')}。',
          succeeded == modules.length
              ? FeedbackKind.success
              : FeedbackKind.warning,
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
                          child: Text('Core 模块',
                              style: theme.textTheme.titleLarge)),
                      if (widget.importModules != null)
                        IconButton(
                          tooltip: '导入模块包',
                          onPressed: _running || _importing || !available
                              ? null
                              : _import,
                          icon: const Icon(Icons.file_open_outlined),
                        ),
                      IconButton(
                        tooltip: '刷新模块状态',
                        onPressed: _running ||
                                _importing ||
                                !available ||
                                _compatible.isEmpty
                            ? null
                            : () => _refresh(_compatible),
                        icon: const Icon(Icons.refresh),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: _running || _importing
                            ? null
                            : () => Navigator.of(context).pop(_summary),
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
                          _currentModule == null
                              ? progress.label
                              : '$_currentModule\n${progress.label}',
                          style: theme.textTheme.bodySmall),
                    ),
                  ],
                  Expanded(
                    child: ListView(
                      children: [
                        if (_summary case final summary?)
                          FeedbackBanner(summary),
                        for (final module in _modules.values) ...[
                          _tile(module, available),
                          if (_results[module.id] case final result?)
                            FeedbackBanner(result),
                          if (_diagnostics[module.id] case final preview?)
                            ExpansionTile(
                              title: const Text('模块诊断'),
                              children: [SelectableText(preview)],
                            ),
                        ],
                      ],
                    ),
                  ),
                  if (_running && _currentModule != null)
                    OutlinedButton(
                      onPressed:
                          _stop ? null : () => setState(() => _stop = true),
                      child: Text(_stop ? '当前项结束后停止' : '完成当前项后停止'),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: available &&
                                  !_running &&
                                  !_importing &&
                                  enable.isNotEmpty
                              ? () => _run(enable, enable: true)
                              : null,
                          child: Text(enable.isEmpty
                              ? '启用所选'
                              : '启用 ${enable.length} 项'),
                        ),
                        OutlinedButton(
                          onPressed: available &&
                                  !_running &&
                                  !_importing &&
                                  disable.isNotEmpty
                              ? () => _run(disable, enable: false)
                              : null,
                          child: Text(disable.isEmpty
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

  Widget _tile(CoreModuleArtifact module, bool available) {
    final compatible = _allowedIds.contains(module.id);
    final status =
        compatible ? _statusLabel(_states[module.id]) : '更新手环或同步器后可用';
    final description =
        module.id == 'file_management' ? '目录预览 · $status' : status;
    return CheckboxListTile(
      key: ValueKey(module.id),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: Text(module.version.isEmpty
          ? _name(module)
          : '${_name(module)} ${module.version}'),
      subtitle: Text(description),
      secondary: !_running && !_importing && available && compatible
          ? switch (_states[module.id]) {
              CoreModuleState.disabled
                  when _importedIds.contains(module.id) &&
                      widget.removeImport != null =>
                IconButton(
                    tooltip: '移除导入包',
                    onPressed: () => _forget(module),
                    icon: const Icon(Icons.delete_outline)),
              CoreModuleState.active
                  when !_diagnostics.containsKey(module.id) =>
                IconButton(
                    tooltip: '读取模块诊断',
                    onPressed: () => _run([module]),
                    icon: const Icon(Icons.description_outlined)),
              _ => null,
            }
          : null,
      value: _selected.contains(module),
      onChanged: _running ||
              _importing ||
              !available ||
              !compatible ||
              !(_canEnable(module) || _canDisable(module))
          ? null
          : (checked) => setState(() {
                if (checked == true) {
                  _selected.add(module);
                } else {
                  _selected.remove(module);
                }
              }),
    );
  }

  static String _statusLabel(CoreModuleState? state) => switch (state) {
        CoreModuleState.active ||
        CoreModuleState.alreadyActive ||
        CoreModuleState.activeCleanupPending ||
        CoreModuleState.stopFailed =>
          '已启用',
        CoreModuleState.disabled => '已停用',
        CoreModuleState.inactiveWithFiles ||
        CoreModuleState.cleanupPending =>
          '已停用 · 待清理文件',
        CoreModuleState.restartRequired => '需要重启恢复',
        _ => '状态待确认',
      };

  static ActionFeedback _feedback(CoreModuleState state) => switch (state) {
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
