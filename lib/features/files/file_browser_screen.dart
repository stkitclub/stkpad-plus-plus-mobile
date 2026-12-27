import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/services/workspace_controller.dart';
import '../../core/syntax/language_spec.dart';
import '../../core/tools/path_utils.dart';
import 'saf_tree_screen.dart';

/// Local workspace file browser + recent files + Android SAF import.
class FileBrowserScreen extends StatefulWidget {
  const FileBrowserScreen({
    super.key,
    required this.workspace,
    this.embedded = false,
  });

  final WorkspaceController workspace;

  /// When true the browser renders without its own [Scaffold]/[AppBar] so it
  /// can live inside the tablet two-pane layout next to the editor.
  final bool embedded;

  @override
  State<FileBrowserScreen> createState() => _FileBrowserScreenState();
}

class _FileBrowserScreenState extends State<FileBrowserScreen> {
  Directory? _rootDir;
  Directory? _currentDir;
  List<FileSystemEntity> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initDir();
  }

  /// Pops the full-screen browser route after opening a file, but leaves the
  /// embedded tablet pane open.
  void _dismissIfPushed() {
    if (widget.embedded) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  Future<void> _openDeviceFolders() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SafTreeScreen(workspace: widget.workspace),
      ),
    );
  }

  void _showError(Object error) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${l10n.tr('common.error')}: $error'),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  Future<void> _initDir() async {
    try {
      final dir = await widget.workspace.getWorkspaceDir();
      if (!mounted) return;
      _rootDir = dir;
      _currentDir = dir;
      await _reload();
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _showError(e);
    }
  }

  Future<void> _reload() async {
    if (_currentDir == null) return;
    if (mounted) setState(() => _loading = true);
    try {
      final list = await _currentDir!.list().toList();
      list.sort((a, b) {
        final aIsDir = a is Directory;
        final bIsDir = b is Directory;
        if (aIsDir != bIsDir) return aIsDir ? -1 : 1;
        return a.path.toLowerCase().compareTo(b.path.toLowerCase());
      });
      if (!mounted) return;
      setState(() {
        _entries = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _entries = [];
        _loading = false;
      });
      _showError(e);
    }
  }

  /// Validates a user-entered single segment and resolves it inside [dir].
  String? _childPath(Directory dir, String name) {
    if (!PathUtils.isValidEntityName(name)) return null;
    final child = '${dir.path}${Platform.pathSeparator}${name.trim()}';
    if (!PathUtils.isWithinRoot(dir.path, child)) return null;
    return child;
  }

  Future<String?> _promptName({
    required String title,
    required String confirmLabel,
    String initial = '',
  }) async {
    final ctrl = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (value) => Navigator.pop(ctx, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.of(ctx).tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return value;
  }

  Future<void> _createFile() async {
    if (_currentDir == null) return;
    final l10n = AppLocalizations.of(context);
    try {
      final name = await _promptName(
        title: l10n.tr('phase4.newFileHere'),
        confirmLabel: l10n.tr('common.confirm'),
        initial: 'new_file.py',
      );
      if (!mounted || name == null || name.isEmpty) return;
      final path = _childPath(_currentDir!, name);
      if (path == null) {
        _showError(l10n.tr('files.invalidName'));
        return;
      }
      final file = File(path);
      if (!await file.exists()) {
        await file.create(recursive: true);
      }
      await widget.workspace.openLocalFile(file.path);
      if (mounted) _dismissIfPushed();
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _createFolder() async {
    if (_currentDir == null) return;
    final l10n = AppLocalizations.of(context);
    try {
      final name = await _promptName(
        title: l10n.tr('files.newFolder'),
        confirmLabel: l10n.tr('common.confirm'),
      );
      if (!mounted || name == null || name.isEmpty) return;
      final path = _childPath(_currentDir!, name);
      if (path == null) {
        _showError(l10n.tr('files.invalidName'));
        return;
      }
      await Directory(path).create(recursive: true);
      await _reload();
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _deleteEntity(FileSystemEntity entity) async {
    final l10n = AppLocalizations.of(context);
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.tr('files.delete')),
          content: Text(l10n.tr('files.confirmDelete')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.tr('common.no')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.tr('common.yes')),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) return;
      if (_rootDir != null &&
          !PathUtils.isWithinRoot(_rootDir!.path, entity.path)) {
        _showError(l10n.tr('files.invalidName'));
        return;
      }
      await entity.delete(recursive: true);
      await _reload();
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _renameEntity(FileSystemEntity entity) async {
    final l10n = AppLocalizations.of(context);
    try {
      final oldName = entity.path.split(Platform.pathSeparator).last;
      final newName = await _promptName(
        title: l10n.tr('files.rename'),
        confirmLabel: l10n.tr('common.apply'),
        initial: oldName,
      );
      if (!mounted || newName == null || newName.isEmpty || newName == oldName) {
        return;
      }
      final parent = entity.parent;
      final newPath = _childPath(parent, newName);
      if (newPath == null) {
        _showError(l10n.tr('files.invalidName'));
        return;
      }
      if (PathUtils.normalize(newPath) == PathUtils.normalize(entity.path)) {
        return;
      }
      if (await FileSystemEntity.type(newPath) != FileSystemEntityType.notFound) {
        _showError(l10n.tr('files.nameExists'));
        return;
      }
      await entity.rename(newPath);
      await _reload();
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _openEntity(FileSystemEntity entity) async {
    final l10n = AppLocalizations.of(context);
    if (entity is Directory) {
      _currentDir = entity;
      await _reload();
      return;
    }
    try {
      final tab = await widget.workspace.openLocalFile(entity.path);
      if (!mounted) return;
      if (tab != null) {
        _dismissIfPushed();
      } else {
        _showError(l10n.tr('files.notFound'));
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _openRecent(String path) async {
    final l10n = AppLocalizations.of(context);
    try {
      final tab = WorkspaceController.isDocumentUri(path)
          ? await widget.workspace.openDocumentUri(path)
          : await widget.workspace.openLocalFile(path);
      if (!mounted) return;
      if (tab != null) {
        _dismissIfPushed();
      } else {
        _showError(l10n.tr('files.notFound'));
      }
    } catch (e) {
      _showError(e);
    }
  }

  /// Desktop right-click menu for files/folders in the explorer.
  Future<void> _showEntityMenu(
    BuildContext context,
    Offset globalPosition,
    FileSystemEntity entity,
    bool isDir,
  ) async {
    final l10n = AppLocalizations.of(context);
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(globalPosition & const Size(1, 1),
          Offset.zero & MediaQuery.sizeOf(context)),
      items: [
        if (!isDir)
          PopupMenuItem(
            value: 'open',
            child: Text(l10n.tr('files.open')),
          ),
        PopupMenuItem(
          value: 'rename',
          child: Text(l10n.tr('files.rename')),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Text(l10n.tr('files.delete')),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'open':
        await _openEntity(entity);
        break;
      case 'rename':
        await _renameEntity(entity);
        break;
      case 'delete':
        await _deleteEntity(entity);
        break;
    }
  }

  Future<void> _showRecentMenu(
    BuildContext context,
    Offset globalPosition,
    String path,
  ) async {
    final l10n = AppLocalizations.of(context);
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(globalPosition & const Size(1, 1),
          Offset.zero & MediaQuery.sizeOf(context)),
      items: [
        PopupMenuItem(value: 'open', child: Text(l10n.tr('files.open'))),
        PopupMenuItem(
          value: 'remove',
          child: Text(l10n.tr('files.removeRecent')),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    if (choice == 'open') {
      await _openRecent(path);
    } else if (choice == 'remove') {
      await widget.workspace.removeRecent(path);
    }
  }

  Future<void> _importSaf() async {
    try {
      final tab = await widget.workspace.importViaSaf();
      if (tab != null && mounted) {
        _dismissIfPushed();
      }
    } catch (e) {
      _showError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canGoUp = _rootDir != null &&
        _currentDir != null &&
        _currentDir!.path != _rootDir!.path;

    final actions = <Widget>[
      IconButton(
        tooltip: l10n.tr('phase4.newFileHere'),
        icon: const Icon(Icons.note_add_outlined),
        onPressed: _createFile,
      ),
      IconButton(
        tooltip: l10n.tr('files.newFolder'),
        icon: const Icon(Icons.create_new_folder_outlined),
        onPressed: _createFolder,
      ),
      IconButton(
        tooltip: l10n.tr('files.importSaf'),
        icon: const Icon(Icons.file_open_outlined),
        onPressed: _importSaf,
      ),
      IconButton(
        tooltip: l10n.tr('files.deviceFolders'),
        icon: const Icon(Icons.account_tree_outlined),
        onPressed: _openDeviceFolders,
      ),
    ];

    final content = Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Row(
              children: [
                if (canGoUp)
                  IconButton(
                    icon: const Icon(Icons.arrow_upward_rounded),
                    onPressed: () async {
                      final next = _currentDir!.parent;
                      if (!PathUtils.isWithinRoot(_rootDir!.path, next.path)) {
                        return;
                      }
                      _currentDir = next;
                      await _reload();
                    },
                  ),
                Expanded(
                  child: Text(
                    '${widget.workspace.workspaceDisplayPath} (${_currentDir?.path ?? ''})',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                if (widget.embedded)
                  IconButton(
                    tooltip: l10n.tr('files.importSaf'),
                    icon: const Icon(Icons.folder_open_rounded),
                    onPressed: _importSaf,
                  )
                else
                  FilledButton.tonalIcon(
                    onPressed: _importSaf,
                    icon: const Icon(Icons.folder_open_rounded, size: 17),
                    label: Text(l10n.tr('files.importSaf')),
                  ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: _loading
                ? Center(
                    child: widget.embedded
                        // Static busy text in the always-visible tablet pane: a
                        // spinner here would animate forever whenever the host
                        // filesystem is slow to answer.
                        ? Text(
                            l10n.tr('common.loading'),
                            style: theme.textTheme.bodySmall,
                          )
                        : const CircularProgressIndicator(),
                  )
                : _entries.isEmpty && widget.workspace.recentPaths.isEmpty
                    ? Center(
                        child: Text(
                          l10n.tr('files.emptyFolder'),
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    : ListView(
                        children: [
                          if (_entries.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: Center(
                                child: Text(
                                  l10n.tr('files.emptyFolder'),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            )
                          else
                            ..._entries.map((entity) {
                              final name =
                                  entity.path.split(Platform.pathSeparator).last;
                              final isDir = entity is Directory;
                              final lang = isDir
                                  ? null
                                  : CodeLanguageX.detectFromFileName(name);
                              final tile = ListTile(
                                leading: Icon(
                                  isDir
                                      ? Icons.folder_rounded
                                      : Icons.description_outlined,
                                  color: isDir
                                      ? theme.colorScheme.secondary
                                      : theme.colorScheme.primary,
                                ),
                                title: Text(name),
                                subtitle: isDir
                                    ? null
                                    : Text(
                                        l10n.tr(lang!.l10nKey),
                                        style: theme.textTheme.bodySmall,
                                      ),
                                onTap: () => _openEntity(entity),
                                trailing: PopupMenuButton<String>(
                                  tooltip: l10n.tr('files.fileActions'),
                                  onSelected: (val) {
                                    if (val == 'rename') _renameEntity(entity);
                                    if (val == 'delete') _deleteEntity(entity);
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'rename',
                                      child: Text(l10n.tr('files.rename')),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text(l10n.tr('files.delete')),
                                    ),
                                  ],
                                ),
                              );
                              return GestureDetector(
                                onLongPressStart: (details) => _showEntityMenu(
                                  context,
                                  details.globalPosition,
                                  entity,
                                  isDir,
                                ),
                                child: tile,
                              );
                            }),
                          if (widget.workspace.recentPaths.isNotEmpty) ...[
                            const Divider(),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                              child: Text(
                                l10n.tr('files.recent'),
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            ...widget.workspace.recentPaths.map((p) {
                              final name = WorkspaceController.isDocumentUri(p)
                                  ? WorkspaceController.documentDisplayName(p)
                                  : p.split(Platform.pathSeparator).last;
                              return GestureDetector(
                                onLongPressStart: (details) =>
                                    _showRecentMenu(
                                        context, details.globalPosition, p),
                                child: ListTile(
                                  leading: const Icon(Icons.history_rounded,
                                      size: 20),
                                  title: Text(name,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle: Text(
                                    p,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  onTap: () => _openRecent(p),
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
          ),
        ],
      );

    if (widget.embedded) {
      return Material(
        color: scheme.surface,
        child: Column(
          children: [
            AppBar(
              toolbarHeight: 46,
              automaticallyImplyLeading: false,
              titleSpacing: 12,
              title: Text(
                l10n.tr('phase4.workspaceExplorer'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              actions: actions,
            ),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr('phase4.workspaceExplorer')),
        actions: actions,
      ),
      body: SafeArea(
        top: false,
        child: content,
      ),
    );
  }
}
