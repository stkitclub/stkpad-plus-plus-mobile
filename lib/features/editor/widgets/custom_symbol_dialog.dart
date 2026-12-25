import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/l10n/app_settings_controller.dart';
import '../../../core/models/toolbar_custom_symbol.dart';
import '../../../core/theme/app_themes.dart';

/// Shows the "Add custom symbol" dialog and returns the configured entry, or
/// null when the user cancels.
Future<ToolbarCustomSymbol?> showAddCustomSymbolDialog(
  BuildContext context, {
  required AppSettingsController settings,
}) {
  return showDialog<ToolbarCustomSymbol>(
    context: context,
    builder: (_) => _AddCustomSymbolDialog(settings: settings),
  );
}

class _AddCustomSymbolDialog extends StatefulWidget {
  const _AddCustomSymbolDialog({required this.settings});

  final AppSettingsController settings;

  @override
  State<_AddCustomSymbolDialog> createState() => _AddCustomSymbolDialogState();
}

class _AddCustomSymbolDialogState extends State<_AddCustomSymbolDialog> {
  final _symbolCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  ToolbarSymbolCategory _category = ToolbarSymbolCategory.operators;
  bool _cursorInside = false;
  String? _error;

  @override
  void dispose() {
    _symbolCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  String? _errorMessage(String? code) {
    final l10n = AppLocalizations.of(context);
    switch (code) {
      case 'required':
        return l10n.tr('toolbar.symbolRequired');
      case 'tooLong':
        return l10n.tr('toolbar.symbolTooLong');
      case 'exists':
        return l10n.tr('toolbar.symbolExists');
      default:
        return null;
    }
  }

  void _submit() {
    final code = AppSettingsController.validateCustomSymbol(
      _symbolCtrl.text,
      toolbarSymbols: widget.settings.toolbarSymbols,
      customSymbols: widget.settings.customSymbols,
    );
    if (code != null) {
      setState(() => _error = _errorMessage(code));
      return;
    }
    Navigator.pop(
      context,
      ToolbarCustomSymbol(
        symbol: _symbolCtrl.text.trim(),
        name: _nameCtrl.text.trim(),
        category: _category,
        cursorInside: _cursorInside,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final error = _error;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.add_box_outlined, size: 22, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(l10n.tr('toolbar.addCustom'))),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _symbolCtrl,
                autofocus: true,
                maxLength: ToolbarCustomSymbol.maxSymbolLength,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  labelText: l10n.tr('toolbar.customSymbol'),
                  hintText: l10n.tr('toolbar.customSymbolHint'),
                  prefixIcon: const Icon(Icons.code_rounded),
                  counterText: '',
                  errorText: error,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: l10n.tr('toolbar.customName'),
                  hintText: l10n.tr('toolbar.customNameHint'),
                  prefixIcon: const Icon(Icons.label_outline_rounded),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.tr('toolbar.customCategory'),
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ToolbarSymbolCategory.values.map((category) {
                  final selected = _category == category;
                  return ChoiceChip(
                    label: Text(l10n.tr(category.l10nKey)),
                    selected: selected,
                    onSelected: (_) => setState(() => _category = category),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.tr('toolbar.insertMode'),
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.keyboard_tab_rounded, size: 16),
                    label: Text(l10n.tr('toolbar.insertAtEnd')),
                    selected: !_cursorInside,
                    onSelected: (_) => setState(() => _cursorInside = false),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.format_indent_increase_rounded, size: 16),
                    label: Text(l10n.tr('toolbar.insertInside')),
                    selected: _cursorInside,
                    onSelected: (_) => setState(() => _cursorInside = true),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lightbulb_outline_rounded,
                        size: 16, color: scheme.secondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.tr('toolbar.tapToRemove'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.tr('common.cancel')),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.tr('common.add')),
        ),
      ],
    );
  }
}
