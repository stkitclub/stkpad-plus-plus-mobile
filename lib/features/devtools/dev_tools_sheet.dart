import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/editor_tab.dart';
import '../../core/theme/app_themes.dart';
import '../../core/tools/dev_utils.dart';

/// Notepad++-style developer utilities: Base64, URL codec, SHA/MD5 hashes, and Hex Color Picker.
class DevToolsSheet extends StatefulWidget {
  const DevToolsSheet({
    super.key,
    required this.tab,
    required this.onApplyResult,
  });

  final EditorTab tab;
  final VoidCallback onApplyResult;

  @override
  State<DevToolsSheet> createState() => _DevToolsSheetState();
}

class _DevToolsSheetState extends State<DevToolsSheet> {
  String? _feedback;
  bool _isError = false;
  late double _r;
  late double _g;
  late double _b;
  String? _hashInput;
  String _sha256 = '';
  String _sha1 = '';
  String _md5 = '';
  String? _colorInput;
  List<String> _detectedColors = const [];

  @override
  void initState() {
    super.initState();
    final initial = _targetText();
    final parsed = DevUtils.parseHexColor(initial) ?? const Color(0xFF6B7280);
    _r = (parsed.r * 255).roundToDouble();
    _g = (parsed.g * 255).roundToDouble();
    _b = (parsed.b * 255).roundToDouble();
  }

  String _targetText() {
    final sel = widget.tab.controller.selection;
    if (sel.isValid && !sel.isCollapsed) {
      return widget.tab.content.substring(sel.start, sel.end);
    }
    return widget.tab.content;
  }

  void _replaceTarget(String output) {
    if (widget.tab.isReadOnly) {
      setState(() {
        _isError = true;
        _feedback = AppLocalizations.of(context).tr('editor.readOnly');
      });
      return;
    }
    final sel = widget.tab.controller.selection;
    if (sel.isValid && !sel.isCollapsed) {
      final updated = widget.tab.content.replaceRange(sel.start, sel.end, output);
      widget.tab.replaceText(updated, cursorOffset: sel.start + output.length);
    } else {
      widget.tab.replaceText(output, cursorOffset: 0);
    }
    widget.onApplyResult();
    setState(() {
      _isError = false;
      _feedback = AppLocalizations.of(context).tr('common.success');
    });
  }

  Future<void> _copyText(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _feedback = AppLocalizations.of(context).tr('common.error');
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _isError = false;
      _feedback = AppLocalizations.of(context).tr('common.copied');
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tokens = AppThemeTokens.of(context);
    final input = _targetText();
    // Hash/detect only when the relevant text changed, not on every slider tick.
    if (_hashInput != input) {
      _hashInput = input;
      _sha256 = DevUtils.sha256Hash(input);
      _sha1 = DevUtils.sha1Hash(input);
      _md5 = DevUtils.md5Hash(input);
    }
    final sha256 = _sha256;
    final sha1 = _sha1;
    final md5 = _md5;
    if (_colorInput != widget.tab.content) {
      _colorInput = widget.tab.content;
      _detectedColors = DevUtils.findHexColors(widget.tab.content);
    }
    final detectedColors = _detectedColors;
    final pickerColor = Color.fromARGB(255, _r.round(), _g.round(), _b.round());
    final pickerHex = DevUtils.toHexString(pickerColor);

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            Text(l10n.tr('phase4.devTools'), style: theme.textTheme.headlineSmall),
            if (_feedback != null) ...[
              const SizedBox(height: 8),
              Text(
                _feedback!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _isError ? theme.colorScheme.error : tokens.success,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: () => _replaceTarget(DevUtils.base64EncodeText(input)),
                  child: Text(l10n.tr('phase4.base64Encode')),
                ),
                FilledButton.tonal(
                  onPressed: () {
                    try {
                      _replaceTarget(DevUtils.base64DecodeText(input));
                    } catch (_) {
                      setState(() {
                        _isError = true;
                        _feedback = l10n.tr('phase4.invalidBase64');
                      });
                    }
                  },
                  child: Text(l10n.tr('phase4.base64Decode')),
                ),
                FilledButton.tonal(
                  onPressed: () => _replaceTarget(DevUtils.urlEncodeText(input)),
                  child: Text(l10n.tr('phase4.urlEncode')),
                ),
                FilledButton.tonal(
                  onPressed: () {
                    try {
                      _replaceTarget(DevUtils.urlDecodeText(input));
                    } catch (_) {
                      setState(() {
                        _isError = true;
                        _feedback = l10n.tr('phase4.invalidUrl');
                      });
                    }
                  },
                  child: Text(l10n.tr('phase4.urlDecode')),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(l10n.tr('phase4.hashGenerator'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            _HashTile(label: 'SHA-256', value: sha256, onCopy: () => _copyText(sha256)),
            _HashTile(label: 'SHA-1', value: sha1, onCopy: () => _copyText(sha1)),
            _HashTile(label: 'MD5', value: md5, onCopy: () => _copyText(md5)),
            const SizedBox(height: 18),
            Text(l10n.tr('phase4.hexColors'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (detectedColors.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: detectedColors.map((hex) {
                  final c = DevUtils.parseHexColor(hex) ?? theme.colorScheme.outline;
                  return ActionChip(
                    avatar: CircleAvatar(backgroundColor: c),
                    label: Text(hex, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    onPressed: () {
                      setState(() {
                        _r = (c.r * 255).roundToDouble();
                        _g = (c.g * 255).roundToDouble();
                        _b = (c.b * 255).roundToDouble();
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: pickerColor,
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            border: Border.all(color: theme.colorScheme.outline),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SelectableText(
                            pickerHex,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.tr('editor.copy'),
                          icon: const Icon(Icons.copy_rounded),
                          onPressed: () => _copyText(pickerHex),
                        ),
                        FilledButton(
                          onPressed: widget.tab.isReadOnly
                              ? null
                              : () {
                                  widget.tab.insertSnippet(pickerHex);
                                  widget.onApplyResult();
                                  Navigator.pop(ctx);
                                },
                          child: Text(l10n.tr('phase4.insertColor')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _ColorSlider(label: 'R', value: _r, color: const Color(0xFFD46A6A), onChanged: (v) => setState(() => _r = v)),
                    _ColorSlider(label: 'G', value: _g, color: const Color(0xFF6BBF7A), onChanged: (v) => setState(() => _g = v)),
                    _ColorSlider(label: 'B', value: _b, color: const Color(0xFF6A9FD4), onChanged: (v) => setState(() => _b = v)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HashTile extends StatelessWidget {
  const _HashTile({required this.label, required this.value, required this.onCopy});
  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        dense: true,
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
        subtitle: SelectableText(
          value,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.copy_rounded, size: 18),
          onPressed: onCopy,
        ),
      ),
    );
  }
}

class _ColorSlider extends StatelessWidget {
  const _ColorSlider({
    required this.label,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  final String label;
  final double value;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 22,
          child: Text(label, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700)),
        ),
        Expanded(
          child: Slider(
            min: 0,
            max: 255,
            activeColor: color,
            value: value,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            value.round().toString(),
            textAlign: TextAlign.right,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ],
    );
  }
}
