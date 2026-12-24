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

/// Mobile-friendly searchable Command Palette (replaces desktop Ctrl+Shift+P).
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

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final q = _query.trim().toLowerCase();

    final filtered = q.isEmpty
        ? widget.commands
        : widget.commands.where((c) {
            return c.title.toLowerCase().contains(q) ||
                (c.subtitle?.toLowerCase().contains(q) ?? false) ||
                c.keywords.toLowerCase().contains(q);
          }).toList();

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 4, 14, 12 + bottomInset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.62,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _queryCtrl,
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.bolt_rounded),
                hintText: l10n.tr('phase4.commandPaletteHint'),
                border: const OutlineInputBorder(),
                isDense: true,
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
                        return ListTile(
                          dense: true,
                          leading: Icon(cmd.icon, size: 20, color: theme.colorScheme.primary),
                          title: Text(
                            cmd.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: cmd.subtitle == null
                              ? null
                              : Text(cmd.subtitle!, style: theme.textTheme.bodySmall),
                          onTap: () {
                            Navigator.pop(ctx);
                            cmd.onRun();
                          },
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
