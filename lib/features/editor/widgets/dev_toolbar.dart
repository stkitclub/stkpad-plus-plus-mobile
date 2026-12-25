import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/models/toolbar_custom_symbol.dart';
import '../../../core/theme/app_themes.dart';

/// Quick-access developer symbol & action bar docked below the editor.
/// Supports user-customized symbol order, visibility and custom symbols.
class DevToolbar extends StatelessWidget {
  const DevToolbar({
    super.key,
    required this.symbols,
    required this.customSymbols,
    required this.onInsert,
    required this.onInsertCustom,
    required this.onAddCustom,
    required this.onRemoveCustom,
    required this.onTab,
    required this.onUndo,
    required this.onRedo,
    required this.canUndo,
    required this.canRedo,
    required this.isReadOnly,
    required this.hapticsEnabled,
  });

  final List<String> symbols;
  final List<ToolbarCustomSymbol> customSymbols;
  final ValueChanged<String> onInsert;
  final ValueChanged<ToolbarCustomSymbol> onInsertCustom;
  final VoidCallback onAddCustom;
  final ValueChanged<ToolbarCustomSymbol> onRemoveCustom;
  final VoidCallback onTab;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final bool canUndo;
  final bool canRedo;
  final bool isReadOnly;
  final bool hapticsEnabled;

  void _tap(VoidCallback action) {
    if (hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
    action();
  }

  Future<void> _confirmRemove(
    BuildContext context,
    ToolbarCustomSymbol symbol,
  ) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('toolbar.remove')),
        content: Text(
          '${l10n.tr('toolbar.remove')}: ${symbol.tooltip}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.tr('toolbar.remove')),
          ),
        ],
      ),
    );
    if (ok == true) onRemoveCustom(symbol);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = AppThemeTokens.of(context);
    final border = theme.dividerTheme.color ?? scheme.outlineVariant;

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: border, width: 1),
        ),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        children: [
          _ActionButton(
            tooltip: l10n.tr('editor.undo'),
            icon: Icons.undo_rounded,
            enabled: canUndo && !isReadOnly,
            onTap: () => _tap(onUndo),
          ),
          _ActionButton(
            tooltip: l10n.tr('editor.redo'),
            icon: Icons.redo_rounded,
            enabled: canRedo && !isReadOnly,
            onTap: () => _tap(onRedo),
          ),
          _Divider(color: tokens.toolbarKeyBorder),
          _KeyChip(
            label: 'Tab',
            isAccent: true,
            enabled: !isReadOnly,
            onTap: () => _tap(onTab),
          ),
          const SizedBox(width: 4),
          ...customSymbols.expand(
            (sym) => [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Tooltip(
                  message: sym.tooltip,
                  child: _KeyChip(
                    label: sym.symbol,
                    isCustom: true,
                    enabled: !isReadOnly,
                    onTap: () => _tap(() => onInsertCustom(sym)),
                    onSecondaryTap: () => _confirmRemove(context, sym),
                    onLongPress: () => _confirmRemove(context, sym),
                  ),
                ),
              ),
            ],
          ),
          if (customSymbols.isNotEmpty)
            _Divider(color: tokens.toolbarKeyBorder),
          ...symbols.map(
            (sym) => Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _KeyChip(
                label: sym,
                enabled: !isReadOnly,
                onTap: () => _tap(() => onInsert(sym)),
              ),
            ),
          ),
          _Divider(color: tokens.toolbarKeyBorder),
          Tooltip(
            message: l10n.tr('toolbar.addCustom'),
            child: Material(
              color: tokens.toolbarKeyFill,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.sm),
                side: BorderSide(color: scheme.primary.withValues(alpha: 0.55)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _tap(onAddCustom),
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: Icon(Icons.add_rounded, size: 19, color: scheme.primary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: color,
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.tooltip,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = enabled
        ? Theme.of(context).colorScheme.onSurface
        : Theme.of(context).disabledColor;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icon, size: 18, color: color),
        ),
      ),
    );
  }
}

class _KeyChip extends StatelessWidget {
  const _KeyChip({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.isAccent = false,
    this.isCustom = false,
    this.onSecondaryTap,
    this.onLongPress,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final bool isAccent;
  final bool isCustom;
  final VoidCallback? onSecondaryTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = AppThemeTokens.of(context);
    final fill = isAccent
        ? tokens.badgeBackground
        : isCustom
            ? scheme.secondaryContainer
            : tokens.toolbarKeyFill;
    final fg = isAccent
        ? tokens.badgeForeground
        : isCustom
            ? scheme.onSecondaryContainer
            : scheme.onSurface;
    final borderColor = isAccent || isCustom
        ? (isCustom ? scheme.secondary : scheme.primary).withValues(alpha: 0.55)
        : tokens.toolbarKeyBorder;

    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        onSecondaryTap: onSecondaryTap,
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: enabled ? fg : fg.withValues(alpha: 0.35),
            ),
          ),
        ),
      ),
    );
  }
}
