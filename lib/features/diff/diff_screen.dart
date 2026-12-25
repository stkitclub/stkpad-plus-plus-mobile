import 'package:material_ui/material_ui.dart';
import '../../core/diff/line_diff.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/services/workspace_controller.dart';
import '../../core/theme/app_themes.dart';

/// Compares any two open tabs with LCS line-by-line diffing.
class DiffScreen extends StatefulWidget {
  const DiffScreen({
    super.key,
    required this.workspace,
    this.initialLeftIndex = 0,
  });

  final WorkspaceController workspace;
  final int initialLeftIndex;

  @override
  State<DiffScreen> createState() => _DiffScreenState();
}

class _DiffScreenState extends State<DiffScreen> {
  late int _leftIdx;
  late int _rightIdx;
  bool _ignoreWhitespace = false;

  @override
  void initState() {
    super.initState();
    final len = widget.workspace.tabs.length;
    _leftIdx = widget.initialLeftIndex.clamp(0, len - 1);
    _rightIdx = len > 1 ? (_leftIdx == 0 ? 1 : 0) : 0;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tabs = widget.workspace.tabs;

    final leftTab = tabs[_leftIdx.clamp(0, tabs.length - 1)];
    final rightTab = tabs[_rightIdx.clamp(0, tabs.length - 1)];
    final diff = computeLineDiff(
      leftTab.content,
      rightTab.content,
      ignoreWhitespace: _ignoreWhitespace,
    );

    final tokens = AppThemeTokens.of(context);
    final addedBg = tokens.diffAddedBackground;
    final removedBg = tokens.diffRemovedBackground;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr('diff.title')),
        actions: [
          IconButton(
            tooltip: l10n.tr('diff.swapSides'),
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: () {
              setState(() {
                final tmp = _leftIdx;
                _leftIdx = _rightIdx;
                _rightIdx = tmp;
              });
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _leftIdx,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.tr('diff.leftTab'),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    items: List.generate(
                      tabs.length,
                      (i) => DropdownMenuItem(
                        value: i,
                        child: Text(tabs[i].title, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) setState(() => _leftIdx = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _rightIdx,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.tr('diff.rightTab'),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    items: List.generate(
                      tabs.length,
                      (i) => DropdownMenuItem(
                        value: i,
                        child: Text(tabs[i].title, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) setState(() => _rightIdx = v);
                    },
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                FilterChip(
                  label: Text(l10n.tr('diff.ignoreWhitespace')),
                  selected: _ignoreWhitespace,
                  onSelected: (v) => setState(() => _ignoreWhitespace = v),
                ),
                const Spacer(),
                Text(
                  '+${diff.addedCount} ${l10n.tr('diff.added')}',
                  style: TextStyle(
                    color: tokens.diffAddedForeground,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '-${diff.removedCount} ${l10n.tr('diff.removed')}',
                  style: TextStyle(
                    color: tokens.diffRemovedForeground,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: diff.isIdentical
                ? Center(
                    child: Text(
                      l10n.tr('diff.identical'),
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : ListView.builder(
                    itemCount: diff.lines.length,
                    itemBuilder: (context, index) {
                      final line = diff.lines[index];
                      Color bg = Colors.transparent;
                      String marker = ' ';
                      if (line.kind == DiffKind.added) {
                        bg = addedBg;
                        marker = '+';
                      } else if (line.kind == DiffKind.removed) {
                        bg = removedBg;
                        marker = '-';
                      }
                      return Container(
                        color: bg,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 30,
                              child: Text(
                                line.leftNumber?.toString() ?? '',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  color: theme.textTheme.bodySmall?.color,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 30,
                              child: Text(
                                line.rightNumber?.toString() ?? '',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  color: theme.textTheme.bodySmall?.color,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 16,
                              child: Text(
                                marker,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: line.kind == DiffKind.added
                                      ? tokens.diffAddedForeground
                                      : line.kind == DiffKind.removed
                                          ? tokens.diffRemovedForeground
                                          : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Expanded(
                              child: SelectableText(
                                line.text,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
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
