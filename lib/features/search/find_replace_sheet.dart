import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/editor_tab.dart';
import '../../core/services/workspace_controller.dart';
import '../../core/tools/search_replacer.dart';

/// Complete Find & Replace modal supporting Regex, Case-sensitive, Whole word, and multi-tab scope.
class FindReplaceSheet extends StatefulWidget {
  const FindReplaceSheet({
    super.key,
    required this.workspace,
    required this.onJumpToMatch,
  });

  final WorkspaceController workspace;
  final void Function(int tabIndex, int start, int end) onJumpToMatch;

  @override
  State<FindReplaceSheet> createState() => _FindReplaceSheetState();
}

class _SearchMatch {
  const _SearchMatch(this.tabIndex, this.start, this.end);
  final int tabIndex;
  final int start;
  final int end;
}

class _FindReplaceSheetState extends State<FindReplaceSheet> {
  final _findCtrl = TextEditingController();
  final _replaceCtrl = TextEditingController();

  bool _regex = false;
  bool _caseSensitive = false;
  bool _wholeWord = false;
  bool _allTabs = false;

  String? _statusMessage;
  bool _isError = false;
  List<_SearchMatch> _matches = [];
  int _currentMatch = -1;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _findCtrl.dispose();
    _replaceCtrl.dispose();
    super.dispose();
  }

  void _scheduleSearch() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 160), () {
      if (mounted) _runSearch();
    });
  }

  ({RegExp? re, String? error}) _compilePattern() {
    final query = _findCtrl.text;
    if (query.isEmpty) return (re: null, error: null);
    var pattern = _regex ? query : RegExp.escape(query);
    if (_wholeWord) {
      pattern = r'\b' + pattern + r'\b';
    }
    try {
      return (
        re: RegExp(pattern, caseSensitive: _caseSensitive, multiLine: true),
        error: null,
      );
    } on FormatException catch (e) {
      return (re: null, error: e.message);
    } catch (_) {
      return (re: null, error: 'Invalid regular expression');
    }
  }

  void _clearAllHighlights() {
    for (final t in widget.workspace.tabs) {
      t.controller.clearSearchHighlight();
    }
  }

  void _setError(String message) {
    _clearAllHighlights();
    setState(() {
      _matches = [];
      _currentMatch = -1;
      _statusMessage = message;
      _isError = true;
    });
  }

  void _runSearch({bool jumpFirst = false}) {
    final l10n = AppLocalizations.of(context);
    final query = _findCtrl.text;
    if (query.isEmpty) {
      _clearAllHighlights();
      setState(() {
        _matches = [];
        _currentMatch = -1;
        _statusMessage = null;
        _isError = false;
      });
      return;
    }

    final compiled = _compilePattern();
    if (compiled.re == null) {
      _setError(l10n.tr('search.invalidRegex'));
      return;
    }
    final re = compiled.re!;

    // Highlight matches directly inside the editor canvas
    for (final tab in widget.workspace.tabs) {
      tab.controller.setSearchHighlight(
        query: _allTabs || tab == widget.workspace.activeTab ? query : null,
        caseSensitive: _caseSensitive,
        regex: _regex,
        wholeWord: _wholeWord,
      );
    }

    final found = <_SearchMatch>[];
    final targetIndices = _allTabs
        ? List.generate(widget.workspace.tabs.length, (i) => i)
        : [widget.workspace.activeIndex];

    for (final idx in targetIndices) {
      final tab = widget.workspace.tabs[idx];
      for (final m in re.allMatches(tab.content)) {
        if (m.end > m.start) {
          found.add(_SearchMatch(idx, m.start, m.end));
        }
      }
    }

    setState(() {
      _matches = found;
      _isError = false;
      if (found.isEmpty) {
        _currentMatch = -1;
        _statusMessage = l10n.tr('search.noMatches');
      } else {
        _currentMatch = 0;
        _statusMessage = l10n.tr(
          'search.matchesCount',
          params: {'count': found.length},
        );
      }
    });

    if (jumpFirst && found.isNotEmpty) {
      final m = found.first;
      widget.onJumpToMatch(m.tabIndex, m.start, m.end);
    }
  }

  void _jump(int delta) {
    if (_matches.isEmpty) {
      _runSearch(jumpFirst: true);
      return;
    }
    final next = (_currentMatch + delta) % _matches.length;
    _currentMatch = next < 0 ? _matches.length - 1 : next;
    final m = _matches[_currentMatch];
    widget.onJumpToMatch(m.tabIndex, m.start, m.end);
    setState(() {});
  }

  String _replacementFor(Match m) {
    if (!_regex) return _replaceCtrl.text;
    return SearchReplacer.expandReplacement(_replaceCtrl.text, m);
  }

  void _replaceOne() {
    final l10n = AppLocalizations.of(context);
    final compiled = _compilePattern();
    if (compiled.re == null) {
      if (_findCtrl.text.isNotEmpty) {
        _setError(l10n.tr('search.invalidRegex'));
      }
      return;
    }
    final re = compiled.re!;
    if (_matches.isEmpty) _runSearch();
    if (_matches.isEmpty) return;

    final idx = _currentMatch.clamp(0, _matches.length - 1);
    final match = _matches[idx];
    final tab = widget.workspace.tabs[match.tabIndex];
    if (tab.isReadOnly) return;

    final content = tab.content;
    final m = match.start <= content.length
        ? re.matchAsPrefix(content, match.start)
        : null;
    final valid = m != null && m.end == match.end && m.end > m.start;
    if (!valid) {
      // Stale match list: recompute and jump to first valid match.
      _runSearch(jumpFirst: true);
      return;
    }

    final replaced = _replacementFor(m);
    final cursor = match.start + replaced.length;
    final nextText = content.replaceRange(match.start, match.end, replaced);
    tab.replaceText(nextText, cursorOffset: cursor);
    widget.workspace.notifyTabUpdated();
    widget.workspace.persistSession();

    _runSearch();
    if (_matches.isNotEmpty) {
      var nextIdx = _matches.indexWhere(
        (x) => x.tabIndex == match.tabIndex && x.start >= cursor,
      );
      if (nextIdx < 0) {
        nextIdx = _matches.indexWhere((x) => x.tabIndex == match.tabIndex);
      }
      if (nextIdx < 0) nextIdx = 0;
      _currentMatch = nextIdx;
      final next = _matches[nextIdx];
      widget.onJumpToMatch(next.tabIndex, next.start, next.end);
    }
    setState(() {
      _statusMessage = l10n.tr('search.replacedCount', params: {'count': 1});
      _isError = false;
    });
  }

  void _replaceAll() {
    final l10n = AppLocalizations.of(context);
    final query = _findCtrl.text;
    if (query.isEmpty) {
      _clearAllHighlights();
      setState(() {
        _matches = [];
        _currentMatch = -1;
        _statusMessage = null;
        _isError = false;
      });
      return;
    }
    final compiled = _compilePattern();
    if (compiled.re == null) {
      _setError(l10n.tr('search.invalidRegex'));
      return;
    }
    final re = compiled.re!;

    final targetIndices = _allTabs
        ? List.generate(widget.workspace.tabs.length, (i) => i)
        : [widget.workspace.activeIndex];

    var totalReplaced = 0;
    for (final idx in targetIndices) {
      final EditorTab tab = widget.workspace.tabs[idx];
      if (tab.isReadOnly) continue;
      if (_regex) {
        final result = SearchReplacer.replaceAllNonEmpty(
          tab.content,
          re,
          _replaceCtrl.text,
        );
        if (result.count > 0) {
          tab.replaceText(result.text, cursorOffset: 0);
          totalReplaced += result.count;
        }
      } else {
        final count = re
            .allMatches(tab.content)
            .where((m) => m.end > m.start)
            .length;
        if (count > 0 && query.isNotEmpty) {
          tab.replaceText(
            tab.content.replaceAll(query, _replaceCtrl.text),
            cursorOffset: 0,
          );
          totalReplaced += count;
        }
      }
    }

    // Old highlights no longer match the replaced text.
    _clearAllHighlights();
    widget.workspace.notifyTabUpdated();
    if (totalReplaced > 0) widget.workspace.persistSession();
    setState(() {
      _matches = [];
      _currentMatch = -1;
      _isError = false;
      _statusMessage = l10n.tr(
        'search.replacedCount',
        params: {'count': totalReplaced},
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.tr('search.title'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              controller: _findCtrl,
              autofocus: true,
              textInputAction: TextInputAction.next,
              onChanged: (_) => _scheduleSearch(),
              onSubmitted: (_) => _runSearch(jumpFirst: true),
              decoration: InputDecoration(
                labelText: l10n.tr('search.find'),
                prefixIcon: const Icon(Icons.search_rounded),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _replaceCtrl,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _replaceOne(),
              decoration: InputDecoration(
                labelText: l10n.tr('search.replace'),
                prefixIcon: const Icon(Icons.find_replace_rounded),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilterChip(
                  label: Text(l10n.tr('search.regex')),
                  selected: _regex,
                  onSelected: (v) {
                    setState(() => _regex = v);
                    _runSearch();
                  },
                ),
                FilterChip(
                  label: Text(l10n.tr('search.caseSensitive')),
                  selected: _caseSensitive,
                  onSelected: (v) {
                    setState(() => _caseSensitive = v);
                    _runSearch();
                  },
                ),
                FilterChip(
                  label: Text(l10n.tr('search.wholeWord')),
                  selected: _wholeWord,
                  onSelected: (v) {
                    setState(() => _wholeWord = v);
                    _runSearch();
                  },
                ),
                FilterChip(
                  label: Text(
                    l10n.tr(_allTabs ? 'search.allOpenTabs' : 'search.currentTab'),
                  ),
                  selected: _allTabs,
                  onSelected: (v) {
                    setState(() => _allTabs = v);
                    _runSearch();
                  },
                ),
              ],
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _statusMessage!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: _isError
                      ? theme.colorScheme.error
                      : theme.colorScheme.secondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                IconButton.outlined(
                  tooltip: l10n.tr('search.findPrev'),
                  icon: const Icon(Icons.keyboard_arrow_up_rounded),
                  onPressed: () => _jump(-1),
                ),
                const SizedBox(width: 6),
                IconButton.outlined(
                  tooltip: l10n.tr('search.findNext'),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  onPressed: () => _jump(1),
                ),
                const SizedBox(width: 6),
                IconButton.outlined(
                  tooltip: l10n.tr('phase3.clearHighlights'),
                  icon: const Icon(Icons.highlight_off_rounded),
                  onPressed: () {
                    _clearAllHighlights();
                    setState(() {
                      _matches = [];
                      _currentMatch = -1;
                      _statusMessage = null;
                      _isError = false;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _replaceOne,
                  child: Text(l10n.tr('search.replace')),
                ),
                FilledButton(
                  onPressed: _replaceAll,
                  child: Text(l10n.tr('search.replaceAll')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
