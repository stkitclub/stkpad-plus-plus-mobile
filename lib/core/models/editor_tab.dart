import 'package:flutter/widgets.dart';
import 'package:stkpad_core/stkpad_core.dart' show EditingOps, TextEditResult;
import '../encoding/text_encodings.dart';
import '../syntax/language_spec.dart';
import '../syntax/syntax_highlighter.dart';

/// Represents a foldable code block discovered by brace or indentation analysis.
class FoldBlock {
  const FoldBlock({
    required this.startLine,
    required this.endLine,
    required this.preview,
  });

  final int startLine; // 0-indexed
  final int endLine; // 0-indexed
  final String preview;
}

class FileStats {
  const FileStats({
    required this.bytes,
    required this.characters,
    required this.words,
    required this.lines,
    required this.selectionLength,
    required this.lineEnding,
  });

  final int bytes;
  final int characters;
  final int words;
  final int lines;
  final int selectionLength;
  final String lineEnding;
}

class UndoSnapshot {
  const UndoSnapshot(this.text, this.selectionOffset);
  final String text;
  final int selectionOffset;
}

/// Manages a complete single-document tab in the STKPad++ multi-tab workspace.
class EditorTab {
  EditorTab({
    required this.id,
    required this.title,
    String initialContent = '',
    this.filePath,
    this.documentUri,
    this.encoding = AppEncoding.utf8,
    this.language = CodeLanguage.plainText,
    this.isPinned = false,
    this.isDirty = false,
    this.isReadOnly = false,
    this.lineEnding = 'LF',
  })  : controller = SyntaxHighlightingController(
          text: initialContent,
          language: language,
        ),
        _savedText = initialContent,
        _savedEncoding = encoding,
        _savedLineEnding = lineEnding {
    _undoStack.add(UndoSnapshot(initialContent, 0));
  }

  final String id;
  String title;

  /// Real filesystem path when the tab is backed by a directly writable file.
  String? filePath;

  /// Android Storage Access Framework URI (`content://...`) when the tab is
  /// backed by a user-selected original document that is written back in place.
  String? documentUri;

  /// True when the tab is backed by an original file (path or SAF document).
  bool get hasBackingFile => filePath != null || documentUri != null;

  AppEncoding encoding;
  CodeLanguage language;
  bool isPinned;
  bool isDirty;
  bool isReadOnly;
  String lineEnding;
  final SyntaxHighlightingController controller;

  final List<UndoSnapshot> _undoStack = [];
  int _undoIndex = 0;
  bool _applyingHistory = false;
  DateTime _lastSnapshotTime = DateTime.fromMillisecondsSinceEpoch(0);
  String _savedText;
  AppEncoding _savedEncoding;
  String _savedLineEnding;
  /// False for a restored session tab whose relative difference to the last
  /// on-disk/saved version is unknown; remains dirty until explicitly saved.
  bool _baselineKnown = true;
  String? _foldCacheText;
  CodeLanguage? _foldCacheLanguage;
  List<FoldBlock> _foldCacheBlocks = const [];
  Set<int> foldedStartLines = <int>{};
  /// 1-based bookmarked line numbers.
  final Set<int> bookmarks = <int>{};

  String get content => controller.text;
  bool get canUndo => _undoIndex > 0;
  bool get canRedo => _undoIndex < _undoStack.length - 1;

  /// Marks the current content as the persisted/saved baseline.
  void markSaved() {
    _savedText = content;
    _savedEncoding = encoding;
    _savedLineEnding = lineEnding;
    _baselineKnown = true;
    isDirty = false;
  }

  bool get _isDifferentFromSaved =>
      !_baselineKnown ||
      controller.text != _savedText ||
      encoding != _savedEncoding ||
      lineEnding != _savedLineEnding;

  void setLanguage(CodeLanguage lang) {
    if (language == lang) return;
    language = lang;
    controller.language = lang;
    foldedStartLines.clear();
    _foldCacheText = null;
  }

  void recordChange({bool forceSnapshot = false}) {
    if (_applyingHistory) return;
    final cur = UndoSnapshot(
      controller.text,
      controller.selection.isValid
          ? controller.selection.baseOffset
          : controller.text.length,
    );

    // No-op: do not create a history entry or mark the tab dirty.
    if (_undoStack.isNotEmpty && _undoStack[_undoIndex].text == cur.text) {
      isDirty = _isDifferentFromSaved;
      return;
    }

    isDirty = _isDifferentFromSaved;
    foldedStartLines.clear();
    _clampBookmarks();
    final now = DateTime.now();

    // Drop redo tail.
    if (_undoIndex < _undoStack.length - 1) {
      _undoStack.removeRange(_undoIndex + 1, _undoStack.length);
    }

    final shouldCoalesce = !forceSnapshot &&
        now.difference(_lastSnapshotTime).inMilliseconds < 450 &&
        _undoStack.length > 1;

    if (shouldCoalesce) {
      // Keep the previous state at index-1 and extend the current entry.
      _undoStack[_undoIndex] = cur;
    } else {
      _undoStack.add(cur);
      if (_undoStack.length > 120) {
        _undoStack.removeAt(0);
      }
      _undoIndex = _undoStack.length - 1;
    }
    _lastSnapshotTime = now;
  }

  void undo() {
    if (!canUndo || isReadOnly) return;
    _applyingHistory = true;
    _undoIndex--;
    final snap = _undoStack[_undoIndex];
    final offset = snap.selectionOffset.clamp(0, snap.text.length);
    controller.value = TextEditingValue(
      text: snap.text,
      selection: TextSelection.collapsed(offset: offset),
    );
    isDirty = _isDifferentFromSaved;
    foldedStartLines.clear();
    _applyingHistory = false;
  }

  void redo() {
    if (!canRedo || isReadOnly) return;
    _applyingHistory = true;
    _undoIndex++;
    final snap = _undoStack[_undoIndex];
    final offset = snap.selectionOffset.clamp(0, snap.text.length);
    controller.value = TextEditingValue(
      text: snap.text,
      selection: TextSelection.collapsed(offset: offset),
    );
    isDirty = _isDifferentFromSaved;
    foldedStartLines.clear();
    _applyingHistory = false;
  }

  void _resetHistory(String text, int selectionOffset) {
    _undoStack
      ..clear()
      ..add(UndoSnapshot(text, selectionOffset));
    _undoIndex = 0;
    _lastSnapshotTime = DateTime.fromMillisecondsSinceEpoch(0);
  }

  void replaceText(String newText, {int? cursorOffset, bool markDirty = true}) {
    final safeOffset = (cursorOffset ?? newText.length).clamp(0, newText.length);
    controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: safeOffset),
    );
    foldedStartLines.clear();
    if (markDirty) {
      recordChange(forceSnapshot: true);
    } else {
      // Reopen/reload: history from another encoding/version must not be undoable.
      _resetHistory(newText, safeOffset);
      _savedText = newText;
      _savedEncoding = encoding;
      _savedLineEnding = lineEnding;
      _baselineKnown = true;
      isDirty = false;
    }
  }

  void insertSnippet(String snippet) {
    if (isReadOnly) return;
    final val = controller.value;
    final sel = val.selection;
    final start = sel.isValid ? sel.start : val.text.length;
    final end = sel.isValid ? sel.end : val.text.length;
    final updated = val.text.replaceRange(start, end, snippet);
    final newPos = start + snippet.length;
    controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: newPos),
    );
    recordChange(forceSnapshot: true);
  }

  /// Auto-indents when the user presses newline (preserving indent & adding after {, :, [, ().
  bool handleSmartNewline(int tabSize, bool useSpaces) {
    if (isReadOnly) return false;
    final sel = controller.selection;
    if (!sel.isValid || !sel.isCollapsed) return false;
    final pos = sel.baseOffset;
    final text = controller.text;
    final lineStart = pos > 0 ? text.lastIndexOf('\n', pos - 1) : -1;
    final start = lineStart == -1 ? 0 : lineStart + 1;
    final beforeCursor = text.substring(start, pos);

    final indentMatch = RegExp(r'^[ \t]*').firstMatch(beforeCursor);
    var indent = indentMatch?.group(0) ?? '';
    final trimmed = beforeCursor.trimRight();
    final unit = useSpaces ? ' ' * tabSize : '\t';
    if (trimmed.endsWith('{') ||
        trimmed.endsWith('[') ||
        trimmed.endsWith('(') ||
        (trimmed.endsWith(':') &&
            (language == CodeLanguage.python || language == CodeLanguage.yaml))) {
      indent += unit;
    }

    insertSnippet('\n$indent');
    return true;
  }

  /// Returns the 0-based inclusive line range covered by the selection.
  /// A selection ending at column 0 of the next line does not include that line.
  ({int startLine, int endLine}) _selectedLineRange() {
    final sel = controller.selection;
    final text = controller.text;
    final start = sel.isValid ? sel.start.clamp(0, text.length) : 0;
    var end = sel.isValid ? sel.end.clamp(0, text.length) : 0;
    if (end > start && end > 0 && text.codeUnitAt(end - 1) == 10) {
      end--;
    }
    return (
      startLine: _lineIndexAtOffset(start),
      endLine: _lineIndexAtOffset(end),
    );
  }

  void toggleComment(int tabSize, bool useSpaces) {
    if (isReadOnly) return;
    final lines = controller.text.split('\n');
    final range = _selectedLineRange();
    final startLine = range.startLine;
    final endLine = range.endLine;
    final sel = controller.selection;

    // Pick the comment syntax for this language.
    String? linePrefix = language.lineCommentPrefix;
    String? blockStart;
    String? blockEnd;
    if (linePrefix == null) {
      if (language == CodeLanguage.css) {
        blockStart = '/*';
        blockEnd = '*/';
      } else if (language == CodeLanguage.html ||
          language == CodeLanguage.xml ||
          language == CodeLanguage.markdown) {
        blockStart = '<!--';
        blockEnd = '-->';
      }
    }
    if (linePrefix == null && blockStart == null) return;

    if (linePrefix != null) {
      var allCommented = true;
      for (var i = startLine; i <= endLine; i++) {
        final trimmed = lines[i].trimLeft();
        if (trimmed.isEmpty) continue;
        if (!trimmed.startsWith(linePrefix)) {
          allCommented = false;
          break;
        }
      }
      for (var i = startLine; i <= endLine; i++) {
        final raw = lines[i];
        if (raw.trim().isEmpty) continue;
        final indentLen = raw.length - raw.trimLeft().length;
        final indent = raw.substring(0, indentLen);
        final body = raw.substring(indentLen);
        if (allCommented) {
          var stripped = body.substring(linePrefix.length);
          if (stripped.startsWith(' ')) stripped = stripped.substring(1);
          lines[i] = '$indent$stripped';
        } else {
          lines[i] = '$indent$linePrefix $body';
        }
      }
    } else {
      final start = blockStart!;
      final end = blockEnd!;
      var allCommented = true;
      for (var i = startLine; i <= endLine; i++) {
        final trimmed = lines[i].trimLeft();
        if (trimmed.isEmpty) continue;
        if (!(trimmed.startsWith(start) && trimmed.endsWith(end))) {
          allCommented = false;
          break;
        }
      }
      for (var i = startLine; i <= endLine; i++) {
        final raw = lines[i];
        if (raw.trim().isEmpty) continue;
        final indentLen = raw.length - raw.trimLeft().length;
        final indent = raw.substring(0, indentLen);
        var body = raw.substring(indentLen);
        if (allCommented) {
          body = body.substring(start.length, body.length - end.length).trim();
          lines[i] = '$indent$body';
        } else {
          lines[i] = '$indent$start $body $end';
        }
      }
    }

    final offset = sel.isValid ? sel.baseOffset.clamp(0, lines.join('\n').length) : 0;
    replaceText(lines.join('\n'), cursorOffset: offset);
  }

  void indentSelection(int tabSize, bool useSpaces, {bool outdent = false}) {
    if (isReadOnly) return;
    final unit = useSpaces ? ' ' * tabSize : '\t';
    final lines = controller.text.split('\n');
    final range = _selectedLineRange();
    final sel = controller.selection;
    final before = controller.text;

    for (var i = range.startLine; i <= range.endLine; i++) {
      if (lines[i].isEmpty && outdent) continue;
      if (outdent) {
        if (lines[i].startsWith('\t')) {
          lines[i] = lines[i].substring(1);
        } else if (lines[i].startsWith(' ' * tabSize)) {
          lines[i] = lines[i].substring(tabSize);
        } else {
          lines[i] = lines[i].replaceFirst(RegExp(r'^ +'), '');
        }
      } else {
        lines[i] = '$unit${lines[i]}';
      }
    }
    final next = lines.join('\n');
    if (next == before) return;

    // Shift cursor/selection positions to follow the edited lines.
    int shiftFor(int offset) {
      if (!sel.isValid) return offset;
      if (outdent) {
        var delta = 0;
        for (var i = range.startLine; i <= range.endLine; i++) {
          final original = before.split('\n')[i];
          final removed = original.length - lines[i].length;
          if (offset > _lineStartOffset(before, i)) delta -= removed;
        }
        return (offset + delta).clamp(0, next.length);
      }
      var delta = 0;
      for (var i = range.startLine; i <= range.endLine; i++) {
        if (offset >= _lineStartOffset(before, i)) delta += unit.length;
      }
      return (offset + delta).clamp(0, next.length);
    }

    final newBase = shiftFor(sel.isValid ? sel.baseOffset : 0);
    final newExtent = shiftFor(sel.isValid ? sel.extentOffset : newBase);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection(
        baseOffset: newBase,
        extentOffset: newExtent,
      ),
    );
    foldedStartLines.clear();
    recordChange(forceSnapshot: true);
  }

  int _lineStartOffset(String text, int line) {
    var offset = 0;
    for (var i = 0; i < line; i++) {
      final nl = text.indexOf('\n', offset);
      if (nl == -1) return text.length;
      offset = nl + 1;
    }
    return offset;
  }

  void sortLines() {
    if (isReadOnly) return;
    final sorted = controller.text.split('\n')..sort();
    final next = sorted.join('\n');
    if (next == controller.text) return;
    final sel = controller.selection;
    final base = sel.isValid ? sel.baseOffset.clamp(0, next.length) : 0;
    final extent = sel.isValid ? sel.extentOffset.clamp(0, next.length) : base;
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
    foldedStartLines.clear();
    recordChange(forceSnapshot: true);
  }

  void removeDuplicateLines() {
    if (isReadOnly) return;
    final seen = <String>{};
    final out = <String>[];
    for (final line in controller.text.split('\n')) {
      if (seen.add(line)) out.add(line);
    }
    final next = out.join('\n');
    if (next == controller.text) return;
    final sel = controller.selection;
    final base = sel.isValid ? sel.baseOffset.clamp(0, next.length) : 0;
    final extent = sel.isValid ? sel.extentOffset.clamp(0, next.length) : base;
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
    foldedStartLines.clear();
    recordChange(forceSnapshot: true);
  }

  void trimTrailingWhitespace() {
    if (isReadOnly) return;
    final next = controller.text
        .split('\n')
        .map((line) => line.replaceFirst(RegExp(r'[ \t]+$'), ''))
        .join('\n');
    if (next == controller.text) return;
    final sel = controller.selection;
    final base = sel.isValid ? sel.baseOffset.clamp(0, next.length) : 0;
    final extent = sel.isValid ? sel.extentOffset.clamp(0, next.length) : base;
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
    foldedStartLines.clear();
    recordChange(forceSnapshot: true);
  }

  void transformCase({required bool upper}) {
    if (isReadOnly) return;
    final sel = controller.selection;
    if (sel.isValid && !sel.isCollapsed) {
      final selected = controller.text.substring(sel.start, sel.end);
      final converted = upper ? selected.toUpperCase() : selected.toLowerCase();
      if (converted == selected) return;
      final next = controller.text.replaceRange(sel.start, sel.end, converted);
      controller.value = TextEditingValue(
        text: next,
        selection: TextSelection(
          baseOffset: sel.start,
          extentOffset: sel.start + converted.length,
        ),
      );
      foldedStartLines.clear();
      recordChange(forceSnapshot: true);
    } else {
      final next = upper
          ? controller.text.toUpperCase()
          : controller.text.toLowerCase();
      if (next == controller.text) return;
      final offset = sel.isValid ? sel.baseOffset.clamp(0, next.length) : 0;
      replaceText(next, cursorOffset: offset);
    }
  }

  int offsetForLine(int oneBasedLine) {
    final lines = controller.text.split('\n');
    final target = (oneBasedLine - 1).clamp(0, lines.length - 1);
    var offset = 0;
    for (var i = 0; i < target; i++) {
      offset += lines[i].length + 1;
    }
    return offset;
  }

  int _lineIndexAtOffset(int offset) {
    final clamped = offset.clamp(0, controller.text.length);
    var count = 0;
    for (var i = 0; i < clamped; i++) {
      if (controller.text.codeUnitAt(i) == 10) count++;
    }
    return count;
  }

  FileStats computeStats() {
    final text = controller.text;
    final words = text.trim().isEmpty
        ? 0
        : text.trim().split(RegExp(r'\s+')).length;
    final lines = text.isEmpty ? 1 : text.split('\n').length;
    final sel = controller.selection;
    final selLen = (sel.isValid && !sel.isCollapsed) ? (sel.end - sel.start).abs() : 0;
    return FileStats(
      bytes: TextEncodingCodec.byteCount(text, encoding),
      characters: text.length,
      words: words,
      lines: lines,
      selectionLength: selLen,
      lineEnding: lineEnding,
    );
  }

  /// Detects foldable blocks (brace `{}` blocks or indent blocks for Python/YAML).
  List<FoldBlock> detectFoldBlocks() {
    if (_foldCacheText == controller.text &&
        _foldCacheLanguage == language) {
      return _foldCacheBlocks;
    }
    final blocks = _computeFoldBlocks();
    _foldCacheText = controller.text;
    _foldCacheLanguage = language;
    _foldCacheBlocks = blocks;
    return blocks;
  }

  List<FoldBlock> _computeFoldBlocks() {
    final lines = controller.text.split('\n');
    final blocks = <FoldBlock>[];

    if (language == CodeLanguage.python || language == CodeLanguage.yaml) {
      for (var i = 0; i < lines.length; i++) {
        final raw = lines[i];
        final trimmed = raw.trimRight();
        if (trimmed.isEmpty || !trimmed.endsWith(':')) continue;
        final baseIndent = raw.length - raw.trimLeft().length;
        var end = i;
        for (var j = i + 1; j < lines.length; j++) {
          if (lines[j].trim().isEmpty) continue;
          final ind = lines[j].length - lines[j].trimLeft().length;
          if (ind > baseIndent) {
            end = j;
          } else {
            break;
          }
        }
        if (end > i) {
          blocks.add(FoldBlock(
            startLine: i,
            endLine: end,
            preview: trimmed.trimLeft(),
          ));
        }
      }
      return blocks;
    }

    final stack = <int>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      String? quote;
      for (var c = 0; c < line.length; c++) {
        final ch = line[c];
        if (quote != null) {
          if (ch == '\\') {
            c++;
          } else if (ch == quote) {
            quote = null;
          }
          continue;
        }
        if (ch == '"' || ch == "'" || ch == '`') {
          quote = ch;
          continue;
        }
        if (ch == '/' && c + 1 < line.length) {
          final next = line[c + 1];
          if (next == '/') break; // rest is a line comment
          if (next == '*') {
            final end = line.indexOf('*/', c + 2);
            if (end == -1) break;
            c = end + 1;
            continue;
          }
        }
        if (ch == '{') {
          stack.add(i);
        } else if (ch == '}' && stack.isNotEmpty) {
          final start = stack.removeLast();
          if (i > start) {
            blocks.add(FoldBlock(
              startLine: start,
              endLine: i,
              preview: lines[start].trim(),
            ));
          }
        }
      }
    }
    blocks.sort((a, b) => a.startLine.compareTo(b.startLine));
    return blocks;
  }

  Map<String, dynamic> toSessionJson() => {
        'id': id,
        'title': title,
        'filePath': filePath,
        'documentUri': documentUri,
        'encoding': encoding.key,
        'language': language.key,
        'isPinned': isPinned,
        'isDirty': isDirty,
        'isReadOnly': isReadOnly,
        'lineEnding': lineEnding,
        'content': content,
      };

  static EditorTab fromSessionJson(Map<String, dynamic> map) {
    final restoredDirty = map['isDirty'] as bool? ?? false;
    final tab = EditorTab(
      id: map['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: map['title'] as String? ?? 'untitled.txt',
      filePath: map['filePath'] as String?,
      documentUri: map['documentUri'] as String?,
      encoding: AppEncodingX.fromKey(map['encoding'] as String?),
      language: CodeLanguageX.fromKey(map['language'] as String?),
      isPinned: map['isPinned'] as bool? ?? false,
      isDirty: restoredDirty,
      isReadOnly: map['isReadOnly'] as bool? ?? false,
      lineEnding: map['lineEnding'] as String? ?? 'LF',
      initialContent: map['content'] as String? ?? '',
    );
    if (restoredDirty) tab._baselineKnown = false;
    return tab;
  }

  static String detectLineEnding(String raw) {
    if (raw.contains('\r\n')) return 'CRLF';
    if (raw.contains('\r')) return 'CR';
    return 'LF';
  }

  void dispose() {
    controller.dispose();
  }

  /// Selects the whole lines [startLine]..[endLine] (0-based inclusive).
  void selectLines(int startLine, int endLine) {
    final text = controller.text;
    if (text.isEmpty) {
      controller.selection = const TextSelection.collapsed(offset: 0);
      return;
    }
    final maxLine = (EditingOps.lineCount(text) - 1).clamp(0, 1 << 30);
    final s = startLine.clamp(0, maxLine);
    final e = endLine.clamp(s, maxLine);
    final startOffset = EditingOps.lineStartOffset(text, s);
    final endOffset = EditingOps.lineStartOffset(text, e + 1);
    controller.selection = TextSelection(
      baseOffset: startOffset,
      extentOffset: endOffset,
    );
  }

  bool _applyEditResult(TextEditResult res) {
    if (!res.changed) return false;
    controller.value = TextEditingValue(
      text: res.text,
      selection: TextSelection(
        baseOffset: res.selectionStart.clamp(0, res.text.length),
        extentOffset: res.selectionEnd.clamp(0, res.text.length),
      ),
    );
    foldedStartLines.clear();
    recordChange(forceSnapshot: true);
    return true;
  }

  /// Duplicates every line touched by the selection and selects the copy.
  bool duplicateSelectedLines() {
    if (isReadOnly) return false;
    final sel = controller.selection;
    final start = sel.isValid ? sel.start : controller.text.length;
    final end = sel.isValid ? sel.end : controller.text.length;
    return _applyEditResult(EditingOps.duplicateLines(controller.text, start, end));
  }

  /// Deletes every line touched by the selection.
  bool deleteSelectedLines() {
    if (isReadOnly) return false;
    final sel = controller.selection;
    final start = sel.isValid ? sel.start : controller.text.length;
    final end = sel.isValid ? sel.end : controller.text.length;
    final res = EditingOps.deleteLines(controller.text, start, end);
    return _applyEditResult(res);
  }

  /// Moves the selected line block up by one line.
  bool moveSelectedLinesUp() {
    if (isReadOnly) return false;
    final sel = controller.selection;
    final start = sel.isValid ? sel.start : controller.text.length;
    final end = sel.isValid ? sel.end : controller.text.length;
    final range = EditingOps.selectedLineRange(controller.text, start, end);
    final res = EditingOps.moveLinesUp(controller.text, start, end);
    if (!res.changed) return false;
    _shiftBookmarksForMove(range.startLine + 1, range.endLine + 1, -1);
    return _applyEditResult(res);
  }

  /// Moves the selected line block down by one line.
  bool moveSelectedLinesDown() {
    if (isReadOnly) return false;
    final sel = controller.selection;
    final start = sel.isValid ? sel.start : controller.text.length;
    final end = sel.isValid ? sel.end : controller.text.length;
    final range = EditingOps.selectedLineRange(controller.text, start, end);
    final res = EditingOps.moveLinesDown(controller.text, start, end);
    if (!res.changed) return false;
    _shiftBookmarksForMove(range.startLine + 1, range.endLine + 1, 1);
    return _applyEditResult(res);
  }

  void _shiftBookmarksForMove(int startLine1, int endLine1, int delta) {
    if (bookmarks.isEmpty) return;
    final updated = <int>{};
    for (final b in bookmarks) {
      if (b >= startLine1 && b <= endLine1) {
        updated.add(b + delta);
      } else if (delta == -1 && b == startLine1 - 1) {
        updated.add(endLine1);
      } else if (delta == 1 && b == endLine1 + 1) {
        updated.add(startLine1);
      } else {
        updated.add(b);
      }
    }
    bookmarks
      ..clear()
      ..addAll(updated);
  }

  void _clampBookmarks() {
    if (bookmarks.isEmpty) return;
    final maxLine = EditingOps.lineCount(controller.text);
    if (maxLine <= 0) {
      bookmarks.clear();
      return;
    }
    bookmarks.removeWhere((line) => line < 1 || line > maxLine);
  }

  /// 1-based line number of the current caret position.
  int get currentLine1Based {
    final text = controller.text;
    if (text.isEmpty) return 1;
    final sel = controller.selection;
    final offset = (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);
    return _lineIndexAtOffset(offset) + 1;
  }

  /// Toggles a bookmark on the line containing the caret.
  /// Returns true if a bookmark was added, false if removed.
  bool toggleBookmarkAtCursor() {
    final line = currentLine1Based;
    if (bookmarks.contains(line)) {
      bookmarks.remove(line);
      return false;
    }
    bookmarks.add(line);
    return true;
  }

  /// Jumps the caret to the next bookmarked line (wrapping around).
  bool nextBookmark() {
    _clampBookmarks();
    if (bookmarks.isEmpty) return false;
    final sorted = bookmarks.toList()..sort();
    final current = currentLine1Based;
    final target = sorted.firstWhere((l) => l > current, orElse: () => sorted.first);
    _jumpToLine1Based(target);
    return true;
  }

  /// Jumps the caret to the previous bookmarked line (wrapping around).
  bool previousBookmark() {
    _clampBookmarks();
    if (bookmarks.isEmpty) return false;
    final sorted = bookmarks.toList()..sort();
    final current = currentLine1Based;
    final before = sorted.where((l) => l < current).toList();
    final target = before.isNotEmpty ? before.last : sorted.last;
    _jumpToLine1Based(target);
    return true;
  }

  void clearBookmarks() {
    bookmarks.clear();
  }

  void _jumpToLine1Based(int line1) {
    final offset = EditingOps.lineStartOffset(controller.text, line1 - 1)
        .clamp(0, controller.text.length);
    controller.selection = TextSelection.collapsed(offset: offset);
  }
}
