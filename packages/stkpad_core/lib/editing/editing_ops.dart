/// Pure-Dart text editing operations, document outline and range search used
/// by both STKPad++ editors.
library;

import '../syntax/language_spec.dart';
import '../tools/search_replacer.dart';

/// Result of a text editing command. Selections are expressed as offsets into
/// [text]; [selectionEnd] is always `>=` [selectionStart].
class TextEditResult {
  const TextEditResult(
    this.text,
    this.selectionStart,
    this.selectionEnd, {
    this.changed = true,
  });

  const TextEditResult.unchanged(String text, int start, int end)
      : this(text, start, end, changed: false);

  final String text;
  final int selectionStart;
  final int selectionEnd;
  final bool changed;
}

/// A 0-based inclusive range of whole lines covered by a selection.
class LineRange {
  const LineRange(this.startLine, this.endLine);
  final int startLine;
  final int endLine;
  int get lineCount => endLine - startLine + 1;
}

/// A symbol discovered in a document, used by the outline view.
class OutlineEntry {
  const OutlineEntry({
    required this.name,
    required this.kind,
    required this.line,
    required this.column,
    this.depth = 0,
  });

  final String name;
  final String kind;
  final int line; // 1-based
  final int column; // 1-based
  final int depth;
}

/// A single match found by [EditingOps.searchInRange].
class SearchMatch {
  const SearchMatch({
    required this.start,
    required this.end,
    required this.line,
    required this.column,
    required this.text,
  });

  final int start;
  final int end;
  final int line; // 1-based
  final int column; // 1-based
  final String text;
}

class EditingOps {
  EditingOps._();

  static int lineStartOffset(String text, int line) {
    if (line <= 0) return 0;
    var offset = 0;
    for (var i = 0; i < line; i++) {
      final nl = text.indexOf('\n', offset);
      if (nl == -1) return text.length;
      offset = nl + 1;
    }
    return offset;
  }

  static int _lineIndexOfOffset(String text, int offset) {
    final clamped = offset.clamp(0, text.length);
    var line = 0;
    for (var i = 0; i < clamped; i++) {
      if (text.codeUnitAt(i) == 10) line++;
    }
    return line;
  }

  static bool _hasTrailingNewline(String text) =>
      text.isNotEmpty && text.endsWith('\n');

  /// Logical lines of [text]: the synthetic empty element produced by a
  /// trailing newline is not a line of its own. Empty text has no lines.
  static List<String> _realLines(String text) {
    if (text.isEmpty) return const [];
    final body = _hasTrailingNewline(text)
        ? text.substring(0, text.length - 1)
        : text;
    return body.split('\n');
  }

  static String _joinLines(List<String> lines, bool trailingNewline) {
    if (lines.isEmpty) return '';
    return lines.join('\n') + (trailingNewline ? '\n' : '');
  }

  /// Number of logical lines in [text]; empty text has 0.
  static int lineCount(String text) => _realLines(text).length;

  /// Returns the whole-line range touched by the selection. A selection that
  /// ends at column 0 of the next line excludes that line, while a selection
  /// reaching the end of the document selects the last logical line.
  static LineRange selectedLineRange(String text, int selStart, int selEnd) {
    if (text.isEmpty) return const LineRange(0, 0);
    var start = selStart.clamp(0, text.length);
    var end = selEnd.clamp(0, text.length);
    if (start > end) {
      final t = start;
      start = end;
      end = t;
    }
    final lines = _realLines(text);
    var startLine = start >= text.length
        ? lines.length - 1
        : _lineIndexOfOffset(text, start);
    if (startLine >= lines.length) startLine = lines.length - 1;
    int endLine;
    if (end >= text.length) {
      if (end == start || text.codeUnitAt(end - 1) != 10) {
        endLine = _lineIndexOfOffset(text, end);
      } else {
        endLine = _lineIndexOfOffset(text, end - 1);
      }
    } else if (end > start && end > 0 && text.codeUnitAt(end - 1) == 10) {
      endLine = _lineIndexOfOffset(text, end - 1);
    } else {
      endLine = _lineIndexOfOffset(text, end);
    }
    if (endLine >= lines.length) endLine = lines.length - 1;
    if (startLine > endLine) startLine = endLine;
    return LineRange(startLine, endLine);
  }

  /// Offset at the end of the content of [line] (before its newline), clamped
  /// to the document length.
  static int lineEndOffsetForMove(String text, int line) {
    if (text.isEmpty) return 0;
    final lines = _realLines(text);
    if (line < 0) return 0;
    if (line >= lines.length) return text.length;
    var offset = 0;
    for (var i = 0; i < line; i++) {
      offset += lines[i].length + 1;
    }
    return (offset + lines[line].length).clamp(0, text.length);
  }

  static TextEditResult _selectLines(
      List<String> out, bool trailingNewline, int first, int last) {
    final next = _joinLines(out, trailingNewline);
    final start = lineStartOffset(next, first);
    // Whole-line selection includes the newline that ends the last line.
    final end = lineStartOffset(next, last + 1);
    return TextEditResult(next, start, end);
  }

  /// Duplicates every line touched by the selection, inserting the copy right
  /// below the original block, and selects the newly inserted copy.
  static TextEditResult duplicateLines(String text, int selStart, int selEnd) {
    if (text.isEmpty) {
      return const TextEditResult.unchanged('', 0, 0);
    }
    final range = selectedLineRange(text, selStart, selEnd);
    final lines = _realLines(text);
    final block = lines.sublist(range.startLine, range.endLine + 1);
    final out = <String>[
      ...lines.sublist(0, range.endLine + 1),
      ...block,
      ...lines.sublist(range.endLine + 1),
    ];
    return _selectLines(out, _hasTrailingNewline(text), range.endLine + 1,
        range.endLine + block.length);
  }

  /// Removes every line touched by the selection. Deleting all lines leaves an
  /// empty document with the caret at offset 0.
  static TextEditResult deleteLines(String text, int selStart, int selEnd) {
    if (text.isEmpty) {
      return const TextEditResult.unchanged('', 0, 0);
    }
    final range = selectedLineRange(text, selStart, selEnd);
    final lines = _realLines(text);
    final startOffset = lineStartOffset(text, range.startLine);
    final out = <String>[
      ...lines.sublist(0, range.startLine),
      ...lines.sublist(range.endLine + 1),
    ];
    if (out.isEmpty) return const TextEditResult('', 0, 0);
    final next = _joinLines(out, _hasTrailingNewline(text));
    final caret = startOffset.clamp(0, next.length);
    return TextEditResult(next, caret, caret);
  }

  /// Moves the selected line block one line up and selects the moved block.
  /// Returns unchanged at the top.
  static TextEditResult moveLinesUp(String text, int selStart, int selEnd) {
    if (text.isEmpty) return const TextEditResult.unchanged('', 0, 0);
    final range = selectedLineRange(text, selStart, selEnd);
    if (range.startLine == 0) {
      return TextEditResult.unchanged(text, selStart, selEnd);
    }
    final lines = _realLines(text);
    final block = lines.sublist(range.startLine, range.endLine + 1);
    final previous = lines[range.startLine - 1];
    final out = <String>[
      ...lines.sublist(0, range.startLine - 1),
      ...block,
      previous,
      ...lines.sublist(range.endLine + 1),
    ];
    return _selectLines(out, _hasTrailingNewline(text), range.startLine - 1,
        range.endLine - 1);
  }

  /// Moves the selected line block one line down and selects the moved block.
  /// Returns unchanged at the bottom.
  static TextEditResult moveLinesDown(String text, int selStart, int selEnd) {
    if (text.isEmpty) return const TextEditResult.unchanged('', 0, 0);
    final range = selectedLineRange(text, selStart, selEnd);
    final lines = _realLines(text);
    if (range.endLine >= lines.length - 1) {
      return TextEditResult.unchanged(text, selStart, selEnd);
    }
    final block = lines.sublist(range.startLine, range.endLine + 1);
    final following = lines[range.endLine + 1];
    final out = <String>[
      ...lines.sublist(0, range.startLine),
      following,
      ...block,
      ...lines.sublist(range.endLine + 2),
    ];
    return _selectLines(out, _hasTrailingNewline(text), range.startLine + 1,
        range.endLine + 1);
  }
  /// Builds a lightweight symbol outline for [language] from [text].
  /// The parser is heuristic (regex/indent based) and never throws.
  static List<OutlineEntry> outline(CodeLanguage language, String text) {
    if (text.trim().isEmpty) return const [];
    try {
      switch (language) {
        case CodeLanguage.json:
          return _jsonOutline(text);
        case CodeLanguage.yaml:
          return _yamlOutline(text);
        case CodeLanguage.markdown:
          return _markdownOutline(text);
        case CodeLanguage.python:
          return _pythonOutline(text);
        case CodeLanguage.javascript:
        case CodeLanguage.typescript:
          return _jsTsOutline(text);
        case CodeLanguage.html:
        case CodeLanguage.xml:
          return _markupOutline(text);
        case CodeLanguage.css:
          return _cssOutline(text);
        case CodeLanguage.sql:
          return _sqlOutline(text);
        case CodeLanguage.c:
        case CodeLanguage.cpp:
        case CodeLanguage.java:
        case CodeLanguage.csharp:
        case CodeLanguage.php:
          return _cFamilyOutline(text);
        case CodeLanguage.plainText:
        case CodeLanguage.bash:
          return const [];
      }
    } catch (_) {
      return const [];
    }
  }

  static List<OutlineEntry> _jsonOutline(String text) {
    final out = <OutlineEntry>[];
    final keyRe = RegExp(r'"((?:[^"\\]|\\.)*)"\s*:');
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('//')) continue;
      // Only consider keys that start the trimmed line or follow a brace/comma
      // separator, which avoids matching keys inside a single-line object.
      final m = keyRe.firstMatch(trimmed);
      if (m == null) continue;
      if (m.start != 0 && trimmed[m.start - 1] != ',' && trimmed[m.start - 1] != '{') {
        continue;
      }
      final indent = line.length - trimmed.length;
      out.add(OutlineEntry(
        name: m.group(1) ?? '',
        kind: 'key',
        line: i + 1,
        column: indent + 1,
        depth: indent ~/ 2,
      ));
    }
    return out;
  }

  static List<OutlineEntry> _yamlOutline(String text) {
    final out = <OutlineEntry>[];
    final lines = text.split('\n');
    final keyRe = RegExp(r'^(\s*)(?:-\s+)?([A-Za-z0-9_.\-/$]+)\s*:(?:\s|$)');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trimLeft().startsWith('#')) continue;
      final m = keyRe.firstMatch(line);
      if (m == null) continue;
      final indent = m.group(1)?.length ?? 0;
      final name = (m.group(2) ?? '').replaceAll(RegExp("^['\"]|['\"]\$"), '');
      if (name.isEmpty) continue;
      out.add(OutlineEntry(
        name: name,
        kind: 'key',
        line: i + 1,
        column: indent + 1,
        depth: indent ~/ 2,
      ));
    }
    return out;
  }

  static List<OutlineEntry> _markdownOutline(String text) {
    final out = <OutlineEntry>[];
    final lines = text.split('\n');
    final headingRe = RegExp(r'^(#{1,6})\s+(.+?)\s*#*\s*$');
    for (var i = 0; i < lines.length; i++) {
      final m = headingRe.firstMatch(lines[i]);
      if (m == null) continue;
      out.add(OutlineEntry(
        name: m.group(2) ?? '',
        kind: 'heading',
        line: i + 1,
        column: 1,
        depth: (m.group(1)?.length ?? 1) - 1,
      ));
    }
    return out;
  }

  static List<OutlineEntry> _pythonOutline(String text) {
    final out = <OutlineEntry>[];
    final lines = text.split('\n');
    final defRe = RegExp(r'^(\s*)(?:async\s+)?def\s+([A-Za-z_]\w*)\s*\(');
    final classRe = RegExp(r'^(\s*)class\s+([A-Za-z_]\w*)');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final classMatch = classRe.firstMatch(line);
      if (classMatch != null) {
        final indent = classMatch.group(1)?.length ?? 0;
        out.add(OutlineEntry(
          name: classMatch.group(2) ?? '',
          kind: 'class',
          line: i + 1,
          column: indent + 1,
          depth: indent ~/ 4,
        ));
        continue;
      }
      final defMatch = defRe.firstMatch(line);
      if (defMatch != null) {
        final indent = defMatch.group(1)?.length ?? 0;
        out.add(OutlineEntry(
          name: defMatch.group(2) ?? '',
          kind: indent > 0 ? 'method' : 'function',
          line: i + 1,
          column: indent + 1,
          depth: indent ~/ 4,
        ));
      }
    }
    return out;
  }

  static List<OutlineEntry> _jsTsOutline(String text) {
    final out = <OutlineEntry>[];
    final lines = text.split('\n');
    var braceDepth = 0;
    var classDepth = -1;
    final classRe =
        RegExp(r'^\s*(?:export\s+(?:default\s+)?)?(?:abstract\s+)?class\s+([A-Za-z_$][\w$]*)');
    final ifaceRe =
        RegExp(r'^\s*(?:export\s+)?(?:interface|type|enum)\s+([A-Za-z_$][\w$]*)');
    final fnRe = RegExp(
        r'^\s*(?:export\s+(?:default\s+)?)?(?:async\s+)?function\s*\*?\s*([A-Za-z_$][\w$]*)\s*\(');
    final arrowRe = RegExp(
        r'^\s*(?:export\s+)?(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:async\s+)?(?:\([^)]*\)|[A-Za-z_$][\w$]*)\s*=>');
    final methodRe = RegExp(
        r'^\s*(?:public\s+|private\s+|protected\s+|static\s+|async\s+|get\s+|set\s+)*([A-Za-z_$][\w$]*)\s*\([^)]*\)\s*(?::\s*[^{]+)?\{\s*$');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trim();
      final indent = line.length - line.trimLeft().length;
      final classMatch = classRe.firstMatch(line);
      final ifaceMatch = ifaceRe.firstMatch(line);
      final fnMatch = fnRe.firstMatch(line);
      final arrowMatch = arrowRe.firstMatch(line);
      if (classMatch != null) {
        classDepth = braceDepth;
        out.add(OutlineEntry(
            name: classMatch.group(1)!,
            kind: 'class',
            line: i + 1,
            column: indent + 1,
            depth: braceDepth));
      } else if (ifaceMatch != null) {
        out.add(OutlineEntry(
            name: ifaceMatch.group(1)!,
            kind: 'type',
            line: i + 1,
            column: indent + 1,
            depth: braceDepth));
      } else if (fnMatch != null) {
        out.add(OutlineEntry(
            name: fnMatch.group(1)!,
            kind: 'function',
            line: i + 1,
            column: indent + 1,
            depth: braceDepth));
      } else if (arrowMatch != null) {
        out.add(OutlineEntry(
            name: arrowMatch.group(1)!,
            kind: 'function',
            line: i + 1,
            column: indent + 1,
            depth: braceDepth));
      } else if (classDepth >= 0 &&
          braceDepth > classDepth &&
          trimmed != '}' &&
          !trimmed.startsWith('//') &&
          !trimmed.startsWith('*')) {
        final method = methodRe.firstMatch(line);
        if (method != null &&
            method.group(1) != 'if' &&
            method.group(1) != 'for' &&
            method.group(1) != 'while' &&
            method.group(1) != 'switch' &&
            method.group(1) != 'catch' &&
            method.group(1) != 'function') {
          out.add(OutlineEntry(
              name: method.group(1)!,
              kind: 'method',
              line: i + 1,
              column: indent + 1,
              depth: braceDepth));
        }
      }
      braceDepth += _braceDelta(line);
      if (braceDepth <= classDepth) classDepth = -1;
    }
    return out;
  }

  static const Set<String> _voidTags = {
    'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta',
    'param', 'source', 'track', 'wbr', '!doctype', '?xml',
  };

  static List<OutlineEntry> _markupOutline(String text) {
    final out = <OutlineEntry>[];
    final tagRe = RegExp(r'<(/?)([A-Za-z_][\w:.\-]*)([^>]*?)(/?)>', dotAll: true);
    final idRe = RegExp(r'''\bid\s*=\s*["']([^"']+)["']''');
    final lineStarts = <int>[0];
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 10) lineStarts.add(i + 1);
    }
    int lineOf(int offset) {
      var lo = 0, hi = lineStarts.length - 1;
      while (lo < hi) {
        final mid = (lo + hi + 1) >> 1;
        if (lineStarts[mid] <= offset) {
          lo = mid;
        } else {
          hi = mid - 1;
        }
      }
      return lo;
    }

    var depth = 0;
    for (final m in tagRe.allMatches(text)) {
      final closing = m.group(1) == '/';
      final tag = (m.group(2) ?? '').toLowerCase();
      final selfClosing = m.group(4) == '/' || _voidTags.contains(tag);
      if (closing) {
        if (depth > 0) depth--;
        continue;
      }
      final attrs = m.group(3) ?? '';
      final id = idRe.firstMatch(attrs)?.group(1);
      final lineIdx = lineOf(m.start);
      out.add(OutlineEntry(
        name: id == null || id.isEmpty ? tag : '$tag#$id',
        kind: 'tag',
        line: lineIdx + 1,
        column: m.start - lineStarts[lineIdx] + 1,
        depth: depth,
      ));
      if (!selfClosing) depth++;
    }
    return out;
  }

  static List<OutlineEntry> _cssOutline(String text) {
    final out = <OutlineEntry>[];
    final lines = text.split('\n');
    final selectorRe = RegExp(r'^([^{}/@][^{}]*?)\s*\{\s*$');
    var depth = 0;
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty || trimmed.startsWith('/*')) continue;
      if (trimmed == '}' || trimmed.startsWith('}')) {
        if (depth > 0) depth--;
        continue;
      }
      if (depth == 0) {
        final m = selectorRe.firstMatch(trimmed);
        if (m != null) {
          final name = m.group(1)!.trim().replaceAll(RegExp(r'\s+'), ' ');
          if (name.isNotEmpty) {
            out.add(OutlineEntry(
                name: name,
                kind: 'selector',
                line: i + 1,
                column: lines[i].indexOf(trimmed) + 1,
                depth: 0));
          }
        }
      }
      depth += _braceDelta(lines[i]);
      if (depth < 0) depth = 0;
    }
    return out;
  }

  static List<OutlineEntry> _sqlOutline(String text) {
    final out = <OutlineEntry>[];
    final lines = text.split('\n');
    final re = RegExp(
      r'^\s*CREATE\s+(?:OR\s+REPLACE\s+)?(?:TEMP(?:ORARY)?\s+)?(TABLE|VIEW|INDEX|FUNCTION|PROCEDURE|TRIGGER|SCHEMA|DATABASE)\s+(?:IF\s+NOT\s+EXISTS\s+)?[`"\[]?([\w.]+)',
      caseSensitive: false,
    );
    for (var i = 0; i < lines.length; i++) {
      final m = re.firstMatch(lines[i]);
      if (m == null) continue;
      out.add(OutlineEntry(
        name: m.group(2) ?? '',
        kind: (m.group(1) ?? '').toLowerCase(),
        line: i + 1,
        column: lines[i].indexOf(RegExp(r'\S')) + 1,
        depth: 0,
      ));
    }
    return out;
  }

  static List<OutlineEntry> _cFamilyOutline(String text) {
    final out = <OutlineEntry>[];
    final lines = text.split('\n');
    final typeRe = RegExp(
        r'^\s*(?:public\s+|private\s+|protected\s+|internal\s+|static\s+|final\s+|abstract\s+|sealed\s+|partial\s+)*(?:class|struct|interface|enum|record|namespace|union)\s+([A-Za-z_]\w*)');
    final fnRe = RegExp(
        r'^\s*(?:(?:public|private|protected|internal|static|final|abstract|virtual|override|async|synchronized|inline|extern|constexpr|const|unsigned|signed|extern)\s+)*[A-Za-z_][\w:<>,\[\]?.*&\s]*?\s+([A-Za-z_~][\w:~]*)\s*\([^;{}]*\)\s*(?:const\s*)?(?:noexcept\s*)?(?::\s*[^{]+)?\{\s*$');
    final ctrl = {
      'if', 'for', 'while', 'switch', 'catch', 'do', 'else', 'return', 'sizeof',
      'new', 'delete', 'throw', 'try', 'using', 'lock', 'foreach', 'synchronized',
    };
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.startsWith('//') || trimmed.startsWith('*') || trimmed.startsWith('#')) {
        continue;
      }
      final indent = line.length - line.trimLeft().length;
      final typeMatch = typeRe.firstMatch(line);
      if (typeMatch != null) {
        out.add(OutlineEntry(
            name: typeMatch.group(1)!,
            kind: 'type',
            line: i + 1,
            column: indent + 1,
            depth: 0));
        continue;
      }
      final fnMatch = fnRe.firstMatch(line);
      if (fnMatch != null) {
        final name = fnMatch.group(1)!;
        final base = name.split('::').last;
        if (ctrl.contains(base)) continue;
        out.add(OutlineEntry(
            name: name,
            kind: 'function',
            line: i + 1,
            column: indent + 1,
            depth: 0));
      }
    }
    return out;
  }

  static int _braceDelta(String line) {
    var delta = 0;
    String? quote;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (quote != null) {
        if (ch == '\\') {
          i++;
        } else if (ch == quote) {
          quote = null;
        }
        continue;
      }
      if (ch == '"' || ch == "'" || ch == '`') {
        quote = ch;
        continue;
      }
      if (ch == '/' && i + 1 < line.length) {
        final next = line[i + 1];
        if (next == '/') break;
        if (next == '*') {
          final end = line.indexOf('*/', i + 2);
          if (end == -1) break;
          i = end + 1;
          continue;
        }
      }
      if (ch == '{') delta++;
      if (ch == '}') delta--;
    }
    return delta;
  }

  /// Compiles [pattern] for an in-document search. Throws [FormatException]
  /// for invalid regular expressions when [regex] is true; returns null for an
  /// empty pattern.
  static RegExp? compileSearch(
    String pattern, {
    bool regex = false,
    bool caseSensitive = true,
    bool wholeWord = false,
  }) {
    if (pattern.isEmpty) return null;
    var source = regex ? pattern : RegExp.escape(pattern);
    if (wholeWord) source = r'\b' + source + r'\b';
    try {
      return RegExp(source, caseSensitive: caseSensitive, multiLine: true);
    } on FormatException {
      rethrow;
    }
  }

  /// Searches only inside the character range `[rangeStart, rangeEnd)` of
  /// [text] (the current selection when invoked as "find in selection").
  /// Matches never cross the range boundary. For regex search, zero-width
  /// matches are skipped.
  static List<SearchMatch> searchInRange(
    String text,
    String pattern, {
    int? rangeStart,
    int? rangeEnd,
    bool regex = false,
    bool caseSensitive = true,
    bool wholeWord = false,
    int maxMatches = 10000,
  }) {
    var start = (rangeStart ?? 0).clamp(0, text.length);
    var end = (rangeEnd ?? text.length).clamp(0, text.length);
    if (start > end) {
      final t = start;
      start = end;
      end = t;
    }
    if (start == end || pattern.isEmpty || maxMatches <= 0) return const [];
    final scoped = text.substring(start, end);
    final re = compileSearch(
      pattern,
      regex: regex,
      caseSensitive: caseSensitive,
      wholeWord: wholeWord,
    );
    if (re == null) return const [];
    final out = <SearchMatch>[];
    for (final m in re.allMatches(scoped)) {
      if (m.end <= m.start) continue;
      out.add(SearchMatch(
        start: start + m.start,
        end: start + m.end,
        line: _lineIndexOfOffset(text, start + m.start) + 1,
        column: start + m.start - lineStartOffset(text, _lineIndexOfOffset(text, start + m.start)) + 1,
        text: m.group(0)!,
      ));
      if (out.length >= maxMatches) break;
    }
    return out;
  }

  /// Replaces matches of [pattern] inside `[rangeStart, rangeEnd)` using
  /// [replacement]. In regex mode `$1`/`$&`/`${name}`/`$$` are expanded via
  /// [SearchReplacer.expandReplacement]. Zero-width matches are left alone.
  static ({String text, int count}) replaceInRange(
    String text,
    String pattern,
    String replacement, {
    int? rangeStart,
    int? rangeEnd,
    bool regex = false,
    bool caseSensitive = true,
    bool wholeWord = false,
    int? limit,
  }) {
    var start = (rangeStart ?? 0).clamp(0, text.length);
    var end = (rangeEnd ?? text.length).clamp(0, text.length);
    if (start > end) {
      final t = start;
      start = end;
      end = t;
    }
    final re = compileSearch(pattern,
        regex: regex, caseSensitive: caseSensitive, wholeWord: wholeWord);
    if (re == null || start == end) return (text: text, count: 0);
    final scoped = text.substring(start, end);
    var count = 0;
    final replaced = scoped.replaceAllMapped(re, (m) {
      if (m.end <= m.start) return m.group(0) ?? '';
      if (limit != null && count >= limit) return m.group(0) ?? '';
      count++;
      return regex
          ? SearchReplacer.expandReplacement(replacement, m)
          : replacement;
    });
    if (count == 0) return (text: text, count: 0);
    return (text: text.replaceRange(start, end, replaced), count: count);
  }
}