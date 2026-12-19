import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../chaos/file_engine.dart';
import '../../chaos/file_export.dart';
import '../../chaos/session.dart';
import '../../chaos/session_scope.dart';
import '../../protocol/cc_client.dart';
import '../../protocol/ops.dart';
import '../component/app_icons.dart';
import '../component/app_controls.dart';
import '../component/back_chevron.dart';
import '../component/feedback_banner.dart';
import '../component/maker_scaffold.dart';
import '../component/paper_card.dart';
import '../theme/motion.dart';
import '../theme/studio_palette.dart';
import '../theme/paper_palette.dart';
import '../theme/tone.dart';

/// 手环文件管理器。
///
/// 手环那边的文件接口是"按路径的增删改查", 没有列表缓存也没有通配符, 所以这里
/// 只做最朴素的浏览器: 进目录、看大小、下载、上传、改名、删除。录像这类文件
/// 通常几十 MB, 下载按 2 KB 分块, 进度条必须真实反映已确认写入的字节。
class FilesScreen extends StatefulWidget {
  const FilesScreen({this.startPath = '/data/chaos', super.key});

  final String startPath;

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  late final ChaosSession _session;
  late final FileEngine? _owner;
  late final bool _captures;
  late String _path;
  List<CcEntry>? _entries;
  bool _busy = false;
  String? _note;
  String? _error;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _session = SessionScope.read(context);
    _owner = _session.engine;
    _captures = _session.hello?.isCubeCore == true &&
        _session.hello?.hasFileBrowse != true;
    _path = _captures ? '/data' : widget.startPath;
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  // A picker can outlive a Bluetooth connection. Never apply a stale file
  // action to a subsequently connected device.
  FileEngine? get _engine {
    if (!_session.isReady || _session.releasing || _session.measuring ||
        !identical(_owner, _session.engine)) {
      return null;
    }
    final access = _session.access;
    final hello = _session.hello;
    if (access == null || !access.granted || !access.allows(CcPerm.read)) {
      return null;
    }
    if (hello != null && hello.isCubeCore && !hello.hasFileBrowse) {
      return _captures && access.allows(CcPerm.mediaRead) ? _owner : null;
    }
    if (hello != null && !access.allowsFileBrowse(hello)) return null;
    return _owner;
  }

  Future<void> _run(Future<void> Function(FileEngine engine) job) async {
    final engine = _engine;
    if (!mounted || _busy) return;
    if (engine == null) {
      setState(() => _error = _session.measuring
          ? '正在测速，请稍后再试。'
          : '文件访问已结束，请重新连接并授权。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _note = null;
      _progress = null;
    });
    try {
      await job(engine);
    } catch (err) {
      if (mounted) setState(() => _error = _readable(err));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  static String _readable(Object err) {
    if (err is PlatformException) return err.message ?? '安卓文件操作失败。';
    if (err is FileSystemException) return '手机文件操作失败（${err.osError?.message ?? err.message}）';
    if (err is CcException) {
      if (err.detail.isNotEmpty) return err.detail;
      return switch (err.status) {
        CcStatus.access => '手环未授权访问此路径。',
        CcStatus.notFound => '文件不存在, 可能刚被删掉。',
        CcStatus.exist => '目标已经存在。',
        CcStatus.noSpace => '手环空间不够。',
        CcStatus.isDir => '这是个目录。',
        CcStatus.notDir => '这不是目录。',
        CcStatus.io => '手环读写失败。',
        _ => '手环返回 ' + err.statusName,
      };
    }
    return err.toString().replaceFirst('Bad state: ', '');
  }

  Future<void> _loadEntries(FileEngine engine, String path) async {
    final list = await engine.listAll(path);
    list.sort((a, b) {
      if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    if (!mounted) return;
    setState(() {
      _path = path;
      _entries = list;
    });
  }

  Future<void> _refresh() => _open(_path);

  Future<void> _open(String path) => _run((engine) => _loadEntries(engine, path));

  void _downloadProgress(int done, int total) {
    if (mounted) setState(() => _progress = done < total ? done / total : null);
  }

  Future<void> _download(CcEntry entry) => _run((engine) async {
        final saved = await FileExport(engine).saveFile(
          _join(_path, entry.name),
          entry.name,
          onProgress: _downloadProgress,
        );
        if (mounted && saved) setState(() => _note = '已保存 ${entry.name}');
      });

  Future<void> _downloadFolder() => _run((engine) async {
        final result = await FileExport(engine).saveDirectory(
          _path,
          onProgress: _downloadProgress,
          onFileSaved: (files) {
            if (mounted) setState(() => _note = '已保存 $files 个文件');
          },
        );
        if (mounted && result != null) {
          setState(() => _note = '已保存 ${result.files} 个文件，共 ${_bytes(result.bytes)}');
        }
      });

  Future<void> _upload() => _run((engine) async {
        final picked = await FilePicker.platform.pickFiles();
        if (picked == null || picked.files.isEmpty || !mounted) return;
        final file = picked.files.single;
        final localPath = file.path;
        final data = file.bytes ??
            (localPath == null
                ? throw StateError('读不到这个文件的内容。')
                : await File(localPath).readAsBytes());
        await engine.writeFile(
          _join(_path, file.name),
          data,
          onProgress: (done, total) {
            if (mounted && total > 0) setState(() => _progress = done / total);
          },
        );
        if (!mounted) return;
        setState(() => _note = '已上传 ${file.name}');
        await _loadEntries(engine, _path);
      });

  Future<void> _rename(CcEntry entry) async {
    final name = await _ask('重命名', '新名字', entry.name);
    if (name == null || name == entry.name || !mounted) return;
    if (name.contains('/')) {
      setState(() => _error = '名字里不能带斜杠。');
      return;
    }
    await _run((engine) async {
      await engine.rename(_join(_path, entry.name), _join(_path, name));
      if (!mounted) return;
      setState(() => _note = '已改名');
      await _loadEntries(engine, _path);
    });
  }

  Future<void> _delete(CcEntry entry) async {
    final ok = await showAppConfirmation(
      context: context,
      title: '删除「${entry.name}」？',
      message: entry.isDir ? '只能删除空目录。' : '此文件会从手环移除。',
      action: '删除',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    await _run((engine) async {
      final path = _join(_path, entry.name);
      if (entry.isDir) {
        await engine.rmdir(path);
      } else {
        await engine.remove(path);
      }
      if (!mounted) return;
      setState(() => _note = '已删除');
      await _loadEntries(engine, _path);
    });
  }

  Future<void> _mkdir() async {
    final name = await _ask('新建文件夹', '名字', '');
    if (name == null || name.isEmpty || !mounted) return;
    await _run((engine) async {
      await engine.mkdir(_join(_path, name));
      if (!mounted) return;
      setState(() => _note = '已创建');
      await _loadEntries(engine, _path);
    });
  }

  Future<String?> _ask(String title, String label, String initial) {
    return showDialog<String>(
      context: context,
      animationStyle: dialogAnimationStyle(context),
      builder: (_) => _FileNameDialog(title: title, label: label, initial: initial),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tone = ToneScope.of(context);
    final theme = Theme.of(context);
    final studio = StudioPalette.isActive(context);
    final access = SessionScope.of(context).access;
    final available = _engine != null;
    final canWrite = !_captures && available &&
        (access?.allows(CcPerm.write) == true ||
            access?.allows(CcPerm.fileWrite) == true);
    final canDelete = !_captures && available &&
        (access?.allows(CcPerm.deleteRename) == true ||
            access?.allows(CcPerm.fileChange) == true);
    final commandBar = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppIcon(AppIcons.folder, size: 18, color: studio ? tone.accent : tone.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Tooltip(
                message: _path,
                child: Text(
                  _path,
                  style: theme.textTheme.bodyMedium?.copyWith(color: tone.muted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (studio) const Divider(height: 1),
        Wrap(
          spacing: 4,
          runSpacing: 2,
          children: [
            AppButton(
              style: AppButtonStyle.plain,
              onPressed: _busy || !available || _path == (_captures ? '/data' : '/') ? null : () => _open(_parent(_path)),
              icon: const AppIcon(Icons.arrow_upward_rounded, size: 17),
              label: const Text('上一级'),
            ),
            AppButton(
              style: AppButtonStyle.plain,
              onPressed: _busy ? null : _refresh,
              icon: const AppIcon(AppIcons.refresh, size: 17),
              label: const Text('刷新'),
            ),
            AppButton(
              style: AppButtonStyle.plain,
              onPressed: _busy || !available ? null : _downloadFolder,
              icon: const AppIcon(AppIcons.download, size: 17),
              label: const Text('下载此目录'),
            ),
          ],
        ),
        if (_busy) LinearProgressIndicator(value: _progress),
      ],
    );
    return MakerScaffold(
      navReserve: false,
      title: '文件',
      subtitle: _session.connected?.name ?? '手环',
      leading: BackChevron(onTap: () => Navigator.of(context).maybePop()),
      actions: _captures ? const <Widget>[] : <Widget>[
        IconButton(
          tooltip: '新建文件夹',
          onPressed: _busy || !canWrite ? null : _mkdir,
          icon: const AppIcon(AppIcons.add),
        ),
        IconButton(
          tooltip: '上传文件',
          onPressed: _busy || !canWrite ? null : _upload,
          icon: const AppIcon(AppIcons.upload),
        ),
      ],
      children: <Widget>[
        studio
            ? PaperCard(padding: const EdgeInsets.fromLTRB(14, 10, 14, 4), child: commandBar)
            : commandBar,
        if (_note case final note?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _busy || _error != null
                ? Text(note, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted))
                : FeedbackBanner(ActionFeedback.success(note)),
          ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FeedbackBanner(_note == null
                ? ActionFeedback.error(error)
                : ActionFeedback.warning(error)),
          ),
        if (!_captures && (!canWrite || !canDelete))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '写权限' + (canWrite ? '已开' : '未开') + ' · 删除权限' + (canDelete ? '已开' : '未开'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted),
            ),
          ),
        PaperCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (!available)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(_session.measuring ? '正在测速…' : '文件访问已结束'),
                )
              else if (_entries == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(_busy ? '正在读取…' : '目录暂不可用', style: theme.textTheme.bodySmall),
                )
              else if (_entries!.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text('空目录', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted)),
                )
              else
                for (final (index, entry) in _entries!.indexed) ...[
                  if (studio && index > 0) const Divider(indent: 38),
                  _FileRow(
                    entry: entry,
                    busy: _busy,
                    tone: tone,
                    onOpen: entry.isDir && !_busy ? () => _open(_join(_path, entry.name)) : null,
                    onDownload: entry.isDir || _busy ? null : () => _download(entry),
                    onRename: _busy || !canDelete ? null : () => _rename(entry),
                    onDelete: _busy || !canDelete ? null : () => _delete(entry),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }

  static String _join(String a, String b) => a.endsWith('/') ? a + b : a + '/' + b;

  static String _parent(String path) {
    if (path == '/' || path.isEmpty) return '/';
    final i = path.lastIndexOf('/');
    return i <= 0 ? '/' : path.substring(0, i);
  }

  static String _bytes(int n) {
    if (n < 1024) return n.toString() + ' B';
    if (n < 1024 * 1024) return (n / 1024).toStringAsFixed(1) + ' KB';
    return (n / 1024 / 1024).toStringAsFixed(2) + ' MB';
  }
}

class _FileNameDialog extends StatefulWidget {
  const _FileNameDialog({required this.title, required this.label, required this.initial});

  final String title;
  final String label;
  final String initial;

  @override
  State<_FileNameDialog> createState() => _FileNameDialogState();
}

class _FileNameDialogState extends State<_FileNameDialog> {
  late final controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void submit() => Navigator.of(context).pop(controller.text.trim());
    final field = AppTextField(
      controller: controller,
      autofocus: true,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(labelText: widget.label),
      onSubmitted: (_) => submit(),
    );
    if (StudioPalette.isActive(context)) {
      return AppAlert(
        title: widget.title,
        content: field,
        action: '确定',
        onConfirm: submit,
      );
    }
    return AlertDialog(
      title: Text(widget.title),
      content: field,
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
        FilledButton(onPressed: submit, child: const Text('确定')),
      ],
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.entry,
    required this.busy,
    required this.tone,
    this.onOpen,
    this.onDownload,
    this.onRename,
    this.onDelete,
  });

  final CcEntry entry;
  final bool busy;
  final PageTone tone;
  final VoidCallback? onOpen;
  final VoidCallback? onDownload;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  Future<void> _showActions(BuildContext context) async {
    final choice = await showAppActionSheet(context, title: entry.name, items: [
      if (onDownload != null) const AppActionSheetItem('download', '下载', icon: AppIcons.download),
      if (onRename != null) const AppActionSheetItem('rename', '重命名', icon: Icons.edit_outlined),
      if (onDelete != null) const AppActionSheetItem('delete', '删除', icon: Icons.delete_outline_rounded, destructive: true),
    ]);
    if (!context.mounted) return;
    _applyAction(choice);
  }

  void _applyAction(String? action) {
    switch (action) {
      case 'download': onDownload?.call();
      case 'rename': onRename?.call();
      case 'delete': onDelete?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final studio = StudioPalette.isActive(context);
    final hasActions = onDownload != null || onRename != null || onDelete != null;
    return InkWell(
      onTap: onOpen,
      onLongPress: studio && hasActions && !busy ? () => _showActions(context) : null,
      borderRadius: BorderRadius.circular(PaperPalette.shapeSm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: <Widget>[
            AppIcon(
              entry.isDir ? AppIcons.folder : AppIcons.file,
              size: 19,
              color: studio && entry.isDir ? tone.accent : tone.muted,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.name,
                    style: theme.textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    entry.isDir ? '目录' : _FilesScreenState._bytes(entry.size),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tone.muted),
                  ),
                ],
              ),
            ),
            if (onDownload != null)
              IconButton(
                tooltip: '下载',
                onPressed: busy ? null : onDownload,
                icon: const AppIcon(AppIcons.download, size: 18),
              ),
            if (studio && (onRename != null || onDelete != null))
              IconButton(
                tooltip: '更多',
                onPressed: busy ? null : () => _showActions(context),
                icon: const AppIcon(Icons.more_horiz_rounded, size: 22),
              )
            else if (!studio && (onRename != null || onDelete != null))
              PopupMenuButton<String>(
              enabled: !busy,
              tooltip: '更多',
              onSelected: _applyAction,
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                if (onRename != null) const PopupMenuItem<String>(value: 'rename', child: Text('重命名')),
                if (onDelete != null) const PopupMenuItem<String>(value: 'delete', child: Text('删除')),
              ],
            ),
            if (studio && entry.isDir && onOpen != null)
              AppIcon(AppIcons.chevronRight, size: 20, color: tone.muted),
          ],
        ),
      ),
    );
  }
}
