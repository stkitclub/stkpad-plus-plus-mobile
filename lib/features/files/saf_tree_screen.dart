import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/services/saf_bridge.dart';
import '../../core/services/workspace_controller.dart';

/// Browser for a user-picked Storage Access Framework folder tree.
///
/// The user picks a root folder once via `ACTION_OPEN_DOCUMENT_TREE`; folders
/// expand lazily through [SafBridge.listTreeChildren] and files open in the
/// workspace through their SAF document URI. No broad storage permission is
/// required beyond the persisted per-tree grant.
class SafTreeScreen extends StatefulWidget {
  const SafTreeScreen({super.key, required this.workspace, this.bridge});

  final WorkspaceController workspace;

  /// Optional override used by tests; defaults to the workspace bridge.
  final SafBridge? bridge;

  @override
  State<SafTreeScreen> createState() => _SafTreeScreenState();
}

class _SafTreeScreenState extends State<SafTreeScreen> {
  late final SafBridge _bridge = widget.bridge ?? widget.workspace.bridge;

  String? _treeUri;
  String _treeName = '';
  final Map<String, List<SafTreeEntry>> _children = {};
  final Set<String> _expanded = {};
  final Set<String> _loading = {};
  bool _picking = false;

  Future<void> _pickFolder() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final doc = await _bridge.openDocumentTree();
      if (!mounted) return;
      if (doc == null || doc.uri.isEmpty) {
        if (mounted) {
          final l10n = AppLocalizations.of(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.tr('files.pickFolder'))),
          );
        }
        return;
      }
      setState(() {
        _treeUri = doc.uri;
        _treeName = doc.name.isEmpty ? doc.uri : doc.name;
        _children.clear();
        _expanded.clear();
        _loading.clear();
      });
      await _loadChildren('');
    } catch (_) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tr('common.error'))),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _loadChildren(String key, {String? parentDocumentId}) async {
    final treeUri = _treeUri;
    if (treeUri == null) return;
    if (_loading.contains(key)) return;
    _loading.add(key);
    try {
      final entries = await _bridge.listTreeChildren(
        treeUri,
        parentDocumentId: parentDocumentId,
      );
      if (!mounted) return;
      setState(() => _children[key] = entries);
    } catch (_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.tr('common.error'))),
      );
    } finally {
      _loading.remove(key);
      if (mounted) setState(() {});
    }
  }

  Future<void> _reload() async {
    if (_treeUri == null) return;
    final expanded = Set<String>.from(_expanded);
    setState(() {
      _children.clear();
      _expanded.clear();
    });
    await _loadChildren('');
    for (final key in expanded) {
      if (!mounted) return;
      setState(() => _expanded.add(key));
      await _loadChildren(key, parentDocumentId: key);
    }
  }

  Future<void> _toggleFolder(SafTreeEntry entry) async {
    if (_expanded.contains(entry.documentId)) {
      setState(() => _expanded.remove(entry.documentId));
      return;
    }
    setState(() => _expanded.add(entry.documentId));
    if (!_children.containsKey(entry.documentId)) {
      await _loadChildren(entry.documentId, parentDocumentId: entry.documentId);
    }
  }

  Future<void> _openFile(SafTreeEntry entry) async {
    final l10n = AppLocalizations.of(context);
    try {
      final tab = await widget.workspace.openDocumentUri(entry.uri);
      if (!mounted) return;
      if (tab == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tr('files.notFound'))),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.tr('files.title')}: ${tab.title}')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.tr('common.error'))),
      );
    }
  }

  List<Widget> _buildRows(String key, int depth, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entries = _children[key];
    if (entries == null) {
      return [
        Padding(
          padding: EdgeInsets.only(left: 16.0 + depth * 20, top: 14, bottom: 14),
          child: const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ];
    }
    if (entries.isEmpty) {
      return [
        Padding(
          padding: EdgeInsets.fromLTRB(16.0 + depth * 20, 12, 16, 12),
          child: Text(
            l10n.tr('files.emptyFolder'),
            style: theme.textTheme.bodySmall,
          ),
        ),
      ];
    }
    final rows = <Widget>[];
    for (final entry in entries) {
      final expanded = _expanded.contains(entry.documentId);
      final leading = entry.isDirectory
          ? Icon(
              expanded ? Icons.folder_open_rounded : Icons.folder_rounded,
              color: scheme.secondary,
            )
          : const Icon(Icons.description_outlined);
      final semanticsLabel = entry.isDirectory
          ? '${entry.name}, ${l10n.tr('files.folder')}'
          : entry.name;
      void onTap() {
        if (entry.isDirectory) {
          _toggleFolder(entry);
        } else {
          _openFile(entry);
        }
      }
      rows.add(
        Semantics(
          container: true,
          button: true,
          expanded: entry.isDirectory ? expanded : null,
          label: semanticsLabel,
          onTap: onTap,
          excludeSemantics: true,
          child: ListTile(
            contentPadding: EdgeInsets.only(left: 16.0 + depth * 20, right: 12),
            leading: leading,
            title: Text(entry.name, overflow: TextOverflow.ellipsis),
            trailing: entry.isDirectory
                ? Icon(
                    expanded
                        ? Icons.expand_more_rounded
                        : Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  )
                : null,
            onTap: onTap,
          ),
        ),
      );
      if (entry.isDirectory && expanded) {
        rows.addAll(_buildRows(entry.documentId, depth + 1, l10n));
      }
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr('files.deviceFolders')),
        actions: [
          IconButton(
            tooltip: l10n.tr('files.refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _treeUri == null ? null : _reload,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _treeUri == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_tree_outlined,
                        size: 48,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.tr('files.deviceFolders'),
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _picking ? null : _pickFolder,
                        icon: const Icon(Icons.folder_open_rounded),
                        label: Text(l10n.tr('files.pickFolder')),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
                    child: Row(
                      children: [
                        Icon(Icons.folder_special_rounded,
                            color: scheme.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _treeName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _picking ? null : _pickFolder,
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          label: Text(l10n.tr('files.pickFolder')),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      children: _buildRows('', 0, l10n),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
