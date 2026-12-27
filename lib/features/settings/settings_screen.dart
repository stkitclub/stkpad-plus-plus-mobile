import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_brand.dart';
import '../../core/encoding/text_encodings.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_settings_controller.dart';
import '../../core/theme/app_themes.dart';
import '../about/about_screen.dart';
import '../editor/widgets/custom_symbol_dialog.dart';
import '../permissions/storage_permissions_screen.dart';

/// Complete settings screen for language, themes, editor ergonomics, and customizable toolbar.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _showToolbarCustomizer(
    BuildContext context,
    AppSettingsController settings,
  ) async {
    final l10n = AppLocalizations.of(context);
    final selected = List<String>.from(settings.toolbarSymbols);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          const allSymbols = AppSettingsController.defaultToolbarSymbols;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: SingleChildScrollView(
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.tr('toolbar.customize'),
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setSheetState(() {
                            selected
                              ..clear()
                              ..addAll(allSymbols);
                          });
                        },
                        child: Text(l10n.tr('toolbar.reset')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: allSymbols.map((sym) {
                      final active = selected.contains(sym);
                      return FilterChip(
                        label: Text(
                          sym,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        selected: active,
                        onSelected: (v) {
                          if (!v && selected.length <= 1) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(l10n.tr('phase3.toolbarEmptyHint'))),
                            );
                            return;
                          }
                          setSheetState(() {
                            if (v) {
                              selected.add(sym);
                            } else {
                              selected.remove(sym);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  if (settings.customSymbols.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      l10n.tr('toolbar.customSection'),
                      style: Theme.of(ctx).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: settings.customSymbols.map((entry) {
                        return InputChip(
                          label: Text(
                            entry.symbol,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          tooltip: entry.tooltip,
                          deleteButtonTooltipMessage: l10n.tr('toolbar.remove'),
                          onDeleted: () async {
                            await settings
                                .removeCustomToolbarSymbol(entry.symbol);
                            setSheetState(() {});
                          },
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final entry = await showAddCustomSymbolDialog(
                          ctx,
                          settings: settings,
                        );
                        if (entry == null) return;
                        final added =
                            await settings.addCustomToolbarSymbol(entry);
                        if (!ctx.mounted) return;
                        setSheetState(() {});
                        if (!added) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(l10n.tr('toolbar.symbolExists')),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(l10n.tr('toolbar.addCustom')),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () async {
                      await settings.setToolbarSymbols(selected);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Text(l10n.tr('common.apply')),
                  ),
                ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = context.watch<AppSettingsController>();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr('settings.title')),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _SectionLabel(text: l10n.tr('settings.language')),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppBrand.supportedLocales.map((code) {
                  return ChoiceChip(
                    label: Text(
                      '${code.toUpperCase()} • ${AppBrand.languageDisplayName(code)}',
                    ),
                    selected: settings.locale.languageCode == code,
                    onSelected: (_) => settings.setLocale(code),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel(text: l10n.tr('settings.appearance')),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppThemeId.values.map((id) {
                  return ChoiceChip(
                    label: Text(l10n.tr(id.l10nKey)),
                    selected: settings.themeId == id,
                    onSelected: (_) => settings.setTheme(id),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel(text: l10n.tr('settings.editorPrefs')),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(l10n.tr('editor.fontSize')),
                  subtitle: Slider(
                    min: 10,
                    max: 28,
                    divisions: 18,
                    value: settings.fontSize,
                    label: settings.fontSize.toStringAsFixed(0),
                    onChanged: settings.setFontSize,
                  ),
                  trailing: Text(
                    '${settings.fontSize.toStringAsFixed(0)} px',
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
                const Divider(),
                ListTile(
                  title: Text(l10n.tr('editor.tabSize')),
                  trailing: DropdownButton<int>(
                    value: settings.tabSize,
                    underline: const SizedBox.shrink(),
                    items: const [2, 4, 8]
                        .map((s) => DropdownMenuItem(value: s, child: Text('$s')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) settings.setTabSize(v);
                    },
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('editor.useSpaces')),
                  value: settings.useSpaces,
                  onChanged: settings.setUseSpaces,
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('editor.wordWrap')),
                  value: settings.wordWrap,
                  onChanged: (_) => settings.toggleWordWrap(),
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('editor.lineNumbers')),
                  value: settings.showLineNumbers,
                  onChanged: settings.setShowLineNumbers,
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('editor.autoIndent')),
                  value: settings.autoIndent,
                  onChanged: settings.setAutoIndent,
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('phase3.autoClosePairs')),
                  value: settings.autoClosePairs,
                  onChanged: settings.setAutoClosePairs,
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('settings.formatOnSave')),
                  subtitle: Text(l10n.tr('settings.formatOnSaveSubtitle')),
                  value: settings.formatOnSave,
                  onChanged: settings.setFormatOnSave,
                ),
                const Divider(),
                ListTile(
                  title: Text(l10n.tr('settings.defaultLineEnding')),
                  subtitle: DropdownButton<String>(
                    value: settings.defaultLineEnding,
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    items: AppSettingsController.allowedLineEndings
                        .map(
                          (ending) => DropdownMenuItem(
                            value: ending,
                            child: Text(
                              ending == 'CRLF'
                                  ? l10n.tr('settings.lineEndingCrlf')
                                  : l10n.tr('settings.lineEndingLf'),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) settings.setDefaultLineEnding(v);
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  title: Text(l10n.tr('settings.defaultEncoding')),
                  subtitle: DropdownButton<AppEncoding>(
                    value: settings.defaultEncoding,
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    items: AppEncoding.values
                        .map(
                          (enc) => DropdownMenuItem(
                            value: enc,
                            child: Text(l10n.tr(enc.l10nKey)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) settings.setDefaultEncoding(v);
                    },
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('settings.backupOnSave')),
                  subtitle: Text(l10n.tr('settings.backupOnSaveSubtitle')),
                  value: settings.backupOnSave,
                  onChanged: settings.setBackupOnSave,
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('phase3.pinchZoom')),
                  value: settings.pinchZoom,
                  onChanged: settings.setPinchZoom,
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('settings.keyboardToolbar')),
                  value: settings.showKeyboardToolbar,
                  onChanged: settings.setShowKeyboardToolbar,
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.tune_rounded),
                  title: Text(l10n.tr('toolbar.customize')),
                  subtitle: Text(
                    settings.toolbarSymbols.join('  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showToolbarCustomizer(context, settings),
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('settings.hapticFeedback')),
                  value: settings.hapticFeedback,
                  onChanged: settings.setHapticFeedback,
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('settings.restoreSession')),
                  value: settings.restoreSession,
                  onChanged: settings.setRestoreSession,
                ),
                const Divider(),
                SwitchListTile(
                  title: Text(l10n.tr('settings.lintChecking')),
                  subtitle: Text(l10n.tr('settings.lintCheckingSubtitle')),
                  value: settings.lintEnabled,
                  onChanged: settings.setLintEnabled,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.folder_shared_outlined),
              title: Text(l10n.tr('permissions.title')),
              subtitle: Text(l10n.tr('permissions.subtitle')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const StoragePermissionsScreen(),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.folder_shared_outlined),
              title: Text(l10n.tr('permissions.title')),
              subtitle: Text(l10n.tr('permissions.subtitle')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const StoragePermissionsScreen(),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: Text(l10n.tr('about.title')),
              subtitle: Text(l10n.tr('app.owner')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AboutScreen()),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(text, style: theme.textTheme.labelSmall),
    );
  }
}
