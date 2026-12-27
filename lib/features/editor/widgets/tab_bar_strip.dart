import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/models/editor_tab.dart';
import '../../../core/services/workspace_controller.dart';
import '../../../core/syntax/language_spec.dart';
import '../../../core/theme/app_themes.dart';

/// Multi-tab strip supporting switch, pin, reorder, rename, duplicate, unsaved dots, and bulk close.
class TabBarStrip extends StatelessWidget {
  const TabBarStrip({
    super.key,
    required this.workspace,
    required this.onNewTab,
    required this.onCompareWith,
  });

  final WorkspaceController workspace;
  final VoidCallback onNewTab;
  final ValueChanged<int> onCompareWith;

  Future<void> _showTabMenu(BuildContext context, int index) async {
    final l10n = AppLocalizations.of(context);
    final tab = workspace.tabs[index];

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: Icon(tab.isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
              title: Text(l10n.tr(tab.isPinned ? 'tabs.unpin' : 'tabs.pin')),
              onTap: () => Navigator.pop(ctx, 'pin'),
            ),
            if (index > 0)
              ListTile(
                leading: const Icon(Icons.arrow_back_rounded),
                title: Text('${l10n.tr('tabs.reorder')} ←'),
                onTap: () => Navigator.pop(ctx, 'moveLeft'),
              ),
            if (index < workspace.tabs.length - 1)
              ListTile(
                leading: const Icon(Icons.arrow_forward_rounded),
                title: Text('${l10n.tr('tabs.reorder')} →'),
                onTap: () => Navigator.pop(ctx, 'moveRight'),
              ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline_rounded),
              title: Text(l10n.tr('tabs.rename')),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_rounded),
              title: Text(l10n.tr('tabs.duplicate')),
              onTap: () => Navigator.pop(ctx, 'duplicate'),
            ),
            if (tab.hasBackingFile)
              ListTile(
                leading: const Icon(Icons.link_rounded),
                title: Text(l10n.tr('tabs.copyPath')),
                onTap: () => Navigator.pop(ctx, 'copyPath'),
              ),
            if (workspace.tabs.length >= 2)
              ListTile(
                leading: const Icon(Icons.compare_arrows_rounded),
                title: Text(l10n.tr('tabs.compareWith')),
                onTap: () => Navigator.pop(ctx, 'compare'),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.close_rounded),
              title: Text(l10n.tr('tabs.close')),
              onTap: () => Navigator.pop(ctx, 'close'),
            ),
            ListTile(
              leading: const Icon(Icons.tab_unselected_rounded),
              title: Text(l10n.tr('tabs.closeOthers')),
              onTap: () => Navigator.pop(ctx, 'closeOthers'),
            ),
            ListTile(
              leading: const Icon(Icons.done_all_rounded),
              title: Text(l10n.tr('tabs.closeSaved')),
              onTap: () => Navigator.pop(ctx, 'closeSaved'),
            ),
            ListTile(
              leading: const Icon(Icons.clear_all_rounded),
              title: Text(l10n.tr('tabs.closeAll')),
              onTap: () => Navigator.pop(ctx, 'closeAll'),
            ),
          ],
        ),
      ),
    );

    if (action == null || !context.mounted) return;
    switch (action) {
      case 'pin':
        workspace.togglePin(index);
        break;
      case 'moveLeft':
        workspace.reorderTab(index, index - 1);
        break;
      case 'moveRight':
        workspace.reorderTab(index, index + 1);
        break;
      case 'rename':
        await _promptRename(context, index, tab);
        break;
      case 'duplicate':
        workspace.duplicateTab(index);
        break;
      case 'copyPath':
        final location = tab.documentUri ?? tab.filePath;
        if (location != null) {
          await Clipboard.setData(ClipboardData(text: location));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.tr('common.copied'))),
            );
          }
        }
        break;
      case 'compare':
        onCompareWith(index);
        break;
      case 'close':
        await _confirmClose(context, index, tab);
        break;
      case 'closeOthers':
        await _confirmBulkClose(
          context,
          dirtyTabs: workspace.tabs
              .where((t) => t != tab && !t.isPinned && t.isDirty)
              .toList(),
          onProceed: () => workspace.closeOtherTabs(index),
        );
        break;
      case 'closeSaved':
        workspace.closeSavedTabs();
        break;
      case 'closeAll':
        await _confirmBulkClose(
          context,
          dirtyTabs: workspace.tabs.where((t) => t.isDirty).toList(),
          onProceed: workspace.closeAllTabs,
        );
        break;
    }
  }

  /// Prompts when a bulk close would discard unsaved work. "Save" saves every
  /// dirty tab that would be closed; a failed save aborts the close.
  Future<void> _confirmBulkClose(
    BuildContext context, {
    required List<EditorTab> dirtyTabs,
    required VoidCallback onProceed,
  }) async {
    if (dirtyTabs.isEmpty) {
      onProceed();
      return;
    }
    final l10n = AppLocalizations.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('files.unsavedPrompt')),
        content: Text(
          dirtyTabs.map((t) => '• ${t.title}').join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: Text(l10n.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: Text(l10n.tr('common.discard')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: Text(l10n.tr('files.saveAll')),
          ),
        ],
      ),
    );
    if (choice == 'discard') {
      onProceed();
    } else if (choice == 'save') {
      try {
        for (final t in dirtyTabs) {
          await workspace.saveTab(t);
        }
        onProceed();
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${l10n.tr('common.error')}: $e'),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        }
      }
    }
  }

  Future<void> _promptRename(BuildContext context, int index, EditorTab tab) async {
    final l10n = AppLocalizations.of(context);
    final ctrl = TextEditingController(text: tab.title);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('tabs.rename')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (value) => Navigator.pop(ctx, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(l10n.tr('common.apply')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null && result.trim().isNotEmpty) {
      try {
        await workspace.renameTab(index, result.trim());
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${l10n.tr('common.error')}: $e'),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        }
      }
    }
  }

  Future<void> _confirmClose(BuildContext context, int index, EditorTab tab) async {
    if (!tab.isDirty) {
      workspace.closeTab(index);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tab.title),
        content: Text(l10n.tr('files.unsavedPrompt')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: Text(l10n.tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: Text(l10n.tr('common.discard')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: Text(l10n.tr('common.save')),
          ),
        ],
      ),
    );
    if (choice == 'save') {
      try {
        final saved = await workspace.saveTab(tab);
        if (!saved) return;
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${l10n.tr('common.error')}: $e'),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        }
        return;
      }
      workspace.closeTab(index);
    } else if (choice == 'discard') {
      workspace.closeTab(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = AppThemeTokens.of(context);
    final border = theme.dividerTheme.color ?? scheme.outlineVariant;

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(bottom: BorderSide(color: border, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: workspace.tabs.length,
              itemBuilder: (context, index) {
                final tab = workspace.tabs[index];
                final active = index == workspace.activeIndex;
                final tabLabel = [
                  tab.title,
                  if (tab.isPinned) l10n.tr('tabs.pin'),
                  if (tab.isDirty) l10n.tr('tabs.unsaved'),
                ].join(', ');
                return Semantics(
                  container: true,
                  button: true,
                  selected: active,
                  label: tabLabel,
                  child: InkWell(
                  onTap: () => workspace.selectTab(index),
                  onLongPress: () => _showTabMenu(context, index),
                  onSecondaryTap: () {
                    workspace.selectTab(index);
                    _showTabMenu(context, index);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: active ? tokens.tabActiveBackground : Colors.transparent,
                      border: Border(
                        bottom: BorderSide(
                          color: active ? scheme.primary : Colors.transparent,
                          width: 2,
                        ),
                        right: BorderSide(color: border.withValues(alpha: 0.55), width: 1),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (tab.isPinned) ...[
                          Icon(Icons.push_pin_rounded,
                              size: 13, color: scheme.secondary),
                          const SizedBox(width: 4),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: active
                                ? tokens.badgeBackground
                                : scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(AppRadii.sm - 2),
                          ),
                          child: ExcludeSemantics(
                            child: Text(
                              tab.language.badge,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.3,
                                color: active
                                    ? tokens.badgeForeground
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: ExcludeSemantics(
                            child: Text(
                              tab.title,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                color: active
                                    ? theme.colorScheme.onSurface
                                    : theme.textTheme.bodySmall?.color,
                              ),
                            ),
                          ),
                        ),
                        if (tab.isDirty) ...[
                          const SizedBox(width: 5),
                          ExcludeSemantics(
                            child: Tooltip(
                              message: l10n.tr('tabs.unsaved'),
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: scheme.secondary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 4),
                        Semantics(
                          container: true,
                          button: true,
                          excludeSemantics: true,
                          label: '${l10n.tr('tabs.close')} ${tab.title}',
                          child: GestureDetector(
                            onTap: () => _confirmClose(context, index, tab),
                            child: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: theme.textTheme.bodySmall?.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                );
              },
            ),
          ),
          IconButton(
            tooltip: l10n.tr('tabs.newTab'),
            icon: const Icon(Icons.add_rounded, size: 20),
            onPressed: onNewTab,
          ),
        ],
      ),
    );
  }
}
