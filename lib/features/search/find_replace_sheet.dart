import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stkpad_core/stkpad_core.dart' show EditingOps;
import '../../core/l10n/app_localizations.dart';
import '../../core/models/editor_tab.dart';
import '../../core/services/workspace_controller.dart';
import '../../core/tools/folder_search.dart';
import '../../core/tools/search_replacer.dart';

/// Complete Find & Replace modal supporting Regex, Case-sensitive, Whole word,
/// in-selection search/replace, open-tab scope and cross-file folder search.
class FindReplaceSheet extends StatefulWidget {
  const FindReplaceSheet({
    super.key,
    required this.workspace,
    required this.onJumpToMatch,
    this.pickFolder,
  });

  final WorkspaceController workspace;
  final void Function(int tabIndex, int start, int end) onJumpToMatch;

  /// Optional folder picker override (used by tests); defaults to the platform
  /// directory picker from `file_picker`.
  final Future<String?> Function()? pickFolder;

  @override
  State<FindReplaceSheet> createState() => _FindReplaceSheetState();
}

class _SearchMatch {
  const _SearchMatch(this.tabIndex, this.start, this.end, {this.filePath});
  final int tabIndex;
  final int start;
  final int end;
  final String? filePath;
}

class _FindReplaceSheetState extends State<FindReplaceSheet> {
  final _findCtrl = TextEditingController();
  final _replaceCtrl = TextEditingController();

  bool _regex = false;
  bool _caseSensitive = false;
  bool _wholeWord = false;
  bool _allTabs = false;
  bool _inSelection = false;
  String? _folderPath;
  String? _folderLabel;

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
    try {
      return (
        re: EditingOps.compileSearch(
          query,
          regex: _regex,
          caseSensitive: _caseSensitive,
          wholeWord: _wholeWord,
        ),
        error: null,
      );
    } on FormatException catch (e) {
      return (re: null, error: e.message);
    }
  }

  String _regexErrorMessage(AppLocalizations l10n, String? message) =>
      l10n.tr('search.regexError', params: {'message': message ?? ''});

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

  ({int start, int end})? _activeSelectionRange() {
    final tab = widget.workspace.activeTab;
    if (tab == null) return null;
    final sel = tab.controller.selection;
    if (!sel.isValid || sel.isCollapsed) return null;
    final max = tab.content.length;
    final start = sel.start.clamp(0, max);
    final end = sel.end.clamp(0, max);
    if (start == end) return null;
    return (start: start, end: end);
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
      _setError(_regexErrorMessage(l10n, compiled.error));
      return;
    }

    if (_folderPath != null) {
      _clearAllHighlights();
      final List<FolderSearchHit> hits;
      try {
        hits = FolderSearch.search(
          _folderPath!,
          query,
          regex: _regex,
          caseSensitive: _caseSensitive,
          wholeWord: _wholeWord,
        );
      } on FormatException catch (e) {
        _setError(_regexErrorMessage(l10n, e.message));
        return;
      }
      final found = <_SearchMatch>[];
      outer:
      for (final hit in hits) {
        for (final m in hit.matches) {
          found.add(_SearchMatch(-1, m.start, m.end, filePath: hit.path));
          if (found.length >= 1000) break outer;
        }
      }
      setState(() {
        _matches = found;
        _currentMatch = found.isEmpty ? -1 : 0;
        _isError = false;
        _statusMessage = found.isEmpty
            ? l10n.tr('search.noMatches')
            : l10n.tr('search.matchesCount', params: {'count': found.length});
      });
      if (jumpFirst && found.isNotEmpty) unawaited(_jumpToMatch(found.first));
      return;
    }

    if (_inSelection) {
      _clearAllHighlights();
      final tab = widget.workspace.activeTab;
      final range = _activeSelectionRange();
      if (tab == null || range == null) {
        setState(() {
          _matches = [];
          _currentMatch = -1;
          _isError = false;
          _statusMessage = l10n.tr('search.noSelection');
        });
        return;
      }
      tab.controller.setSearchHighlight(
        query: query,
        caseSensitive: _caseSensitive,
        regex: _regex,
        wholeWord: _wholeWord,
      );
      final found = <_SearchMatch>[];
      try {
        final matches = EditingOps.searchInRange(
          tab.content,
          query,
          rangeStart: range.start,
          rangeEnd: range.end,
          regex: _regex,
          caseSensitive: _caseSensitive,
          wholeWord: _wholeWord,
        );
        for (final m in matches) {
          found.add(
            _SearchMatch(widget.workspace.activeIndex, m.start, m.end),
          );
        }
      } on FormatException catch (e) {
        _setError(_regexErrorMessage(l10n, e.message));
        return;
      }
      setState(() {
        _matches = found;
        _currentMatch = found.isEmpty ? -1 : 0;
        _isError = false;
        _statusMessage = found.isEmpty
            ? l10n.tr('search.noMatches')
            : l10n.tr('search.matchesCount', params: {'count': found.length});
      });
      if (jumpFirst && found.isNotEmpty) unawaited(_jumpToMatch(found.first));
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
      _currentMatch = found.isEmpty ? -1 : 0;
      _isError = false;
      _statusMessage = found.isEmpty
          ? l10n.tr('search.noMatches')
          : l10n.tr('search.matchesCount', params: {'count': found.length});
    });

    if (jumpFirst && found.isNotEmpty) unawaited(_jumpToMatch(found.first));
  }

  Future<void> _jumpToMatch(_SearchMatch m) async {
    var idx = m.tabIndex;
    if (m.filePath != null) {
      idx = widget.workspace.tabs.indexWhere((t) => t.filePath == m.filePath);
      if (idx < 0) {
        EditorTab? opened;
        try {
          opened = await widget.workspace.openLocalFile(m.filePath!);
        } catch (_) {
          return;
        }
        if (opened == null) return;
        idx = widget.workspace.tabs.indexOf(opened);
      }
    }
    if (idx < 0) return;
    widget.onJumpToMatch(idx, m.start, m.end);
  }

  void _jump(int delta) {
    if (_matches.isEmpty) {
      _runSearch(jumpFirst: true);
      return;
    }
    final next = (_currentMatch + delta) % _matches.length;
    _currentMatch = next < 0 ? _matches.length - 1 : next;
    final m = _matches[_currentMatch];
    unawaited(_jumpToMatch(m));
    setState(() {});
  }

  Future<void> _toggleFolderScope(bool selected) async {
    if (!selected) {
      setState(() {
        _folderPath = null;
        _folderLabel = null;
      });
      _runSearch();
      return;
    }
    final l10n = AppLocalizations.of(context);
    String? path;
    try {
      path = widget.pickFolder != null
          ? await widget.pickFolder!()
          : await FilePicker.platform.getDirectoryPath();
    } catch (_) {
      if (mounted) _setError(l10n.tr('search.pickFolderFailed'));
      return;
    }
    if (!mounted || path == null || path.trim().isEmpty) return;
    final parts = path.split(RegExp(r'[\\/]'));
    final label = parts.isEmpty ? path : parts.last;
    setState(() {
      _folderPath = path;
      _folderLabel = label.isEmpty ? path : label;
      _inSelection = false;
      _allTabs = false;
    });
    _runSearch();
  }

  String _replacementFor(Match m) {
    if (!_regex) return _replaceCtrl.text;
    return SearchReplacer.expandReplacement(_replaceCtrl.text, m);
  }

  void _replaceOne() {
    if (_folderPath != null) return;
    final l10n = AppLocalizations.of(context);
    final compiled = _compilePattern();
    if (compiled.re == null) {
      if (_findCtrl.text.isNotEmpty) {
        _setError(_regexErrorMessage(l10n, compiled.error));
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
    final selectionBefore = tab.controller.selection;
    tab.replaceText(nextText, cursorOffset: cursor);
    if (_inSelection) {
      final delta = replaced.length - (match.end - match.start);
      final max = nextText.length;
      tab.controller.selection = TextSelection(
        baseOffset: selectionBefore.start.clamp(0, max),
        extentOffset: (selectionBefore.end + delta).clamp(0, max),
      );
    }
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
    if (_folderPath != null) return;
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
      _setError(_regexErrorMessage(l10n, compiled.error));
      return;
    }

    var totalReplaced = 0;
    if (_inSelection) {
      final tab = widget.workspace.activeTab;
      final range = _activeSelectionRange();
      if (tab == null || range == null) {
        setState(() {
          _matches = [];
          _currentMatch = -1;
          _isError = false;
          _statusMessage = l10n.tr('search.noSelection');
        });
        return;
      }
      if (!tab.isReadOnly) {
        try {
          final result = EditingOps.replaceInRange(
            tab.content,
            query,
            _replaceCtrl.text,
            rangeStart: range.start,
            rangeEnd: range.end,
            regex: _regex,
            caseSensitive: _caseSensitive,
            wholeWord: _wholeWord,
          );
          if (result.count > 0) {
            final delta = result.text.length - tab.content.length;
            tab.replaceText(result.text, cursorOffset: 0);
            final max = result.text.length;
            tab.controller.selection = TextSelection(
              baseOffset: range.start.clamp(0, max),
              extentOffset: (range.end + delta).clamp(0, max),
            );
            totalReplaced += result.count;
          }
        } on FormatException catch (e) {
          _setError(_regexErrorMessage(l10n, e.message));
          return;
        }
      }
    } else {
      final targetIndices = _allTabs
          ? List.generate(widget.workspace.tabs.length, (i) => i)
          : [widget.workspace.activeIndex];

      for (final idx in targetIndices) {
        final EditorTab tab = widget.workspace.tabs[idx];
        if (tab.isReadOnly) continue;
        try {
          final result = EditingOps.replaceInRange(
            tab.content,
            query,
            _replaceCtrl.text,
            regex: _regex,
            caseSensitive: _caseSensitive,
            wholeWord: _wholeWord,
          );
          if (result.count > 0) {
            tab.replaceText(result.text, cursorOffset: 0);
            totalReplaced += result.count;
          }
        } on FormatException catch (e) {
          _setError(_regexErrorMessage(l10n, e.message));
          return;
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
                    setState(() {
                      _allTabs = v;
                      if (v) {
                        _inSelection = false;
                        _folderPath = null;
                        _folderLabel = null;
                      }
                    });
                    _runSearch();
                  },
                ),
                FilterChip(
                  label: Text(l10n.tr('search.inSelection')),
                  selected: _inSelection,
                  onSelected: (v) {
                    setState(() {
                      _inSelection = v;
                      if (v) {
                        _allTabs = false;
                        _folderPath = null;
                        _folderLabel = null;
                      }
                    });
                    _runSearch();
                  },
                ),
                FilterChip(
                  label: Text(
                    _folderLabel == null
                        ? l10n.tr('search.folder')
                        : '${l10n.tr('search.folder')}: $_folderLabel',
                  ),
                  selected: _folderPath != null,
                  onSelected: _toggleFolderScope,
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
                  onPressed: _folderPath != null ? null : _replaceOne,
                  child: Text(l10n.tr('search.replace')),
                ),
                FilledButton(
                  onPressed: _folderPath != null ? null : _replaceAll,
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
