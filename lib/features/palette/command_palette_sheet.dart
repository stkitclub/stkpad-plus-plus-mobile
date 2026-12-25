import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_localizations.dart';

class PaletteCommand {
  const PaletteCommand({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onRun,
    this.keywords = '',
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String keywords;
  final VoidCallback onRun;
}

/// Searchable Command Palette (bottom sheet that also works on desktop).
///
/// Keyboard: Up/Down moves the highlight, Enter runs the highlighted command
/// (the first match by default), Esc closes the sheet.
class CommandPaletteSheet extends StatefulWidget {
  const CommandPaletteSheet({
    super.key,
    required this.commands,
  });

  final List<PaletteCommand> commands;

  @override
  State<CommandPaletteSheet> createState() => _CommandPaletteSheetState();
}

class _CommandPaletteSheetState extends State<CommandPaletteSheet> {
  final _queryCtrl = TextEditingController();
  String _query = '';
  int _selectedIndex = 0;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  List<PaletteCommand> _filtered() {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.commands;
    return widget.commands.where((c) {
      return c.title.toLowerCase().contains(q) ||
          (c.subtitle?.toLowerCase().contains(q) ?? false) ||
          c.keywords.toLowerCase().contains(q);
    }).toList();
  }

  void _run(PaletteCommand command) {
    Navigator.pop(context);
    command.onRun();
  }

  void _moveSelection(List<PaletteCommand> items, int delta) {
    if (items.isEmpty) return;
    setState(() {
      _selectedIndex =
          (_selectedIndex + delta) % items.length;
      if (_selectedIndex < 0) _selectedIndex += items.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final filtered = _filtered();
    final selected = filtered.isEmpty
        ? -1
        : _selectedIndex.clamp(0, filtered.length - 1);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 4, 14, 12 + bottomInset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.62,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Focus(
              onKeyEvent: (node, event) {
                if (event is! KeyDownEvent) return KeyEventResult.ignored;
                if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                  _moveSelection(filtered, 1);
                  return KeyEventResult.handled;
                }
                if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                  _moveSelection(filtered, -1);
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(
                controller: _queryCtrl,
                autofocus: true,
                textInputAction: TextInputAction.go,
                onChanged: (v) => setState(() {
                  _query = v;
                  _selectedIndex = 0;
                }),
                onSubmitted: (_) {
                  if (selected >= 0) _run(filtered[selected]);
                },
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.bolt_rounded),
                  hintText: l10n.tr('phase4.commandPaletteHint'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        l10n.tr('phase4.noCommands'),
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final cmd = filtered[i];
                        final isSelected = i == selected;
                        return ListTile(
                          dense: true,
                          selected: isSelected,
                          selectedTileColor:
                              theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          leading: Icon(cmd.icon,
                              size: 20, color: theme.colorScheme.primary),
                          title: Text(
                            cmd.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: cmd.subtitle == null
                              ? null
                              : Text(cmd.subtitle!,
                                  style: theme.textTheme.bodySmall),
                          onTap: () => _run(cmd),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
