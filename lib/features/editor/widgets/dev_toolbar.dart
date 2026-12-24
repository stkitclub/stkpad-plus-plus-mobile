import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_themes.dart';

/// Quick-access mobile developer symbol & action bar docked above the keyboard.
/// Supports user-customized symbol order and visibility.
class DevToolbar extends StatelessWidget {
  const DevToolbar({
    super.key,
    required this.symbols,
    required this.onInsert,
    required this.onTab,
    required this.onUndo,
    required this.onRedo,
    required this.canUndo,
    required this.canRedo,
    required this.isReadOnly,
    required this.hapticsEnabled,
  });

  final List<String> symbols;
  final ValueChanged<String> onInsert;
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final bg = theme.colorScheme.surface;
    final border = theme.dividerTheme.color ?? theme.colorScheme.outlineVariant;

    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: bg,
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
          Container(
            width: 1,
            height: 20,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: tokens.toolbarKeyBorder,
          ),
          _KeyChip(
            label: 'Tab',
            isAccent: true,
            enabled: !isReadOnly,
            onTap: () => _tap(onTab),
          ),
          const SizedBox(width: 4),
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
        ],
      ),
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
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final bool isAccent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = AppThemeTokens.of(context);
    final fill = isAccent ? tokens.badgeBackground : tokens.toolbarKeyFill;
    final fg = isAccent ? tokens.badgeForeground : scheme.onSurface;
    final borderColor = isAccent ? scheme.primary.withValues(alpha: 0.55) : tokens.toolbarKeyBorder;

    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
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
