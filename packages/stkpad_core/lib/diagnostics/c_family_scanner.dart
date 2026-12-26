import 'raw_diagnostic.dart';
import '../syntax/language_spec.dart';

/// Lightweight scanner shared by C, C++, C#, Java and PHP.
///
/// Checks block comments, string literals (including raw/verbatim/text-block
/// and heredoc forms), bracket balance, `#if/#endif` preprocessor balance for
/// C/C++/C# and PHP `<?php ... ?>` island boundaries.
void scanCFamily(String source, RawDiagnosticSink sink, CodeLanguage language) {
  try {
    _CFamilyScanner(source, sink, language).run();
  } catch (_) {
    // Never let a scanner bug reach the editor.
  }
}

enum _CLang { c, cpp, csharp, java, php }

const Set<String> _cControlWords = {'if', 'while', 'for', 'switch', 'catch'};

class _CFBracket {
  final String char;
  final int offset;
  final String? control;
  _CFBracket(this.char, this.offset, {this.control});
}

class _PreFrame {
  final int offset;
  final String directive;
  final List<_CFBracket> snapshot;
  _PreFrame(this.offset, this.directive, this.snapshot);
}

class _CFamilyScanner {
  final String s;
  final int n;
  final RawDiagnosticSink sink;
  final _CLang lang;
  final List<_CFBracket> stack = [];
  final List<_PreFrame> _pre = [];
  int i = 0;
  bool lineHasCode = false;
  bool inCode = true;
  String? pendingControl;
  int interpNesting = 0;

  _CFamilyScanner(this.s, this.sink, CodeLanguage language)
      : n = s.length,
        lang = _mapLang(language);

  static _CLang _mapLang(CodeLanguage language) {
    switch (language) {
      case CodeLanguage.cpp:
        return _CLang.cpp;
      case CodeLanguage.csharp:
        return _CLang.csharp;
      case CodeLanguage.java:
        return _CLang.java;
      case CodeLanguage.php:
        return _CLang.php;
      default:
        return _CLang.c;
    }
  }

  bool get _usesPreprocessor =>
      lang == _CLang.c || lang == _CLang.cpp || lang == _CLang.csharp;

  String _msgKey(String suffix) => 'diagnostics.$suffix';

  void run() {
    if (lang == _CLang.php) {
      inCode = false;
    }
    while (i < n) {
      if (!inCode) {
        // PHP host HTML: scan for the next opening tag.
        final open = _findPhpOpen(i);
        if (open < 0) {
          i = n;
          return;
        }
        i = open;
        inCode = true;
        lineHasCode = false;
        pendingControl = null;
        continue;
      }
      _codeStep();
    }
    if (lang == _CLang.php) {
      // Report unclosed PHP brackets as well.
    }
    // Unclosed preprocessor conditionals.
    for (final frame in _pre) {
      sink.error('preprocessor.unclosed', frame.offset, frame.directive.length,
          _msgKey('preprocessorUnclosed'),
          params: {'directive': frame.directive});
    }
    // Unclosed brackets.
    for (final b in stack) {
      sink.error('c.bracket', b.offset, 1, _msgKey('unclosedBracket'),
          params: {'char': b.char});
    }
  }

  int _findPhpOpen(int from) {
    var at = from;
    while (at < n) {
      final p = s.indexOf('<?', at);
      if (p < 0) return -1;
      if (s.startsWith('<?php', p)) {
        // Must be followed by whitespace, EOF or `;`? PHP accepts `<?php` + ws.
        return p + 5;
      }
      if (s.startsWith('<?=', p)) return p + 3;
      at = p + 2;
    }
    return -1;
  }

  void _codeStep() {
    final c = s.codeUnitAt(i);
    if (c == 0x0A || c == 0x0D) {
      lineHasCode = false;
      i++;
      return;
    }
    if (c == 0x20 || c == 0x09 || c == 0x0B || c == 0x0C) {
      i++;
      return;
    }
    // PHP closing tag.
    if (lang == _CLang.php && c == 0x3F && _at(i + 1) == 0x3E /* ?> */) {
      inCode = false;
      i += 2;
      pendingControl = null;
      return;
    }
    // Preprocessor directives (only at the beginning of a line).
    if (_usesPreprocessor && c == 0x23 /* # */ && !lineHasCode) {
      _handleDirective();
      return;
    }
    // Comments.
    if (c == 0x2F && _at(i + 1) == 0x2F) {
      i += 2;
      while (i < n && s.codeUnitAt(i) != 0x0A && s.codeUnitAt(i) != 0x0D) {
        i++;
      }
      return;
    }
    if (lang == _CLang.php && c == 0x23 /* # */ && _at(i + 1) != 0x5B /* [ */) {
      i++;
      while (i < n && s.codeUnitAt(i) != 0x0A && s.codeUnitAt(i) != 0x0D) {
        i++;
      }
      return;
    }
    if (c == 0x2F && _at(i + 1) == 0x2A /* / * */) {
      final start = i;
      final end = s.indexOf('*/', i + 2);
      if (end < 0) {
        sink.error('c.comment', start, 2, _msgKey('unterminatedComment'));
        i = n;
      } else {
        i = end + 2;
      }
      return;
    }
    // PHP heredoc / nowdoc.
    if (lang == _CLang.php && c == 0x3C && s.startsWith('<<<', i)) {
      if (_tryPhpHeredoc()) {
        lineHasCode = true;
        pendingControl = null;
        return;
      }
    }
    // C++ raw string literal.
    if (lang == _CLang.cpp && _tryCppRaw()) {
      lineHasCode = true;
      pendingControl = null;
      return;
    }
    // C# verbatim / interpolated / raw strings.
    if (lang == _CLang.csharp && (c == 0x40 || c == 0x24)) {
      if (_tryCSharpPrefixedString()) {
        lineHasCode = true;
        pendingControl = null;
        return;
      }
    }
    // String and character literals.
    if (c == 0x22 || c == 0x27) {
      lineHasCode = true;
      pendingControl = null;
      final start = i;
      // Text block / raw string: three or more double quotes.
      if (c == 0x22 && _at(i + 1) == 0x22 && _at(i + 2) == 0x22) {
        var k = 0;
        while (_at(i + k) == 0x22) {
          k++;
        }
        _textBlock(start, k, backslashEscapes: lang != _CLang.csharp);
        return;
      }
      _normalString(start, c == 0x22 ? 0x22 : 0x27);
      return;
    }
    // Identifiers / keywords.
    if (_isIdentStart(c) || (lang == _CLang.php && c == 0x24 /* $ */)) {
      final start = i;
      i++;
      while (i < n && _isIdentPart(s.codeUnitAt(i))) {
        i++;
      }
      final word = s.substring(start, i);
      pendingControl = _cControlWords.contains(word) ? word : null;
      lineHasCode = true;
      return;
    }
    // Numbers.
    if (c >= 0x30 && c <= 0x39) {
      i++;
      while (i < n) {
        final d = s.codeUnitAt(i);
        if (_isIdentPart(d) || d == 0x2E) {
          i++;
        } else if (d == 0x27 && lang == _CLang.cpp) {
          i++;
        } else {
          break;
        }
      }
      lineHasCode = true;
      pendingControl = null;
      return;
    }
    // Brackets.
    if (c == 0x28 || c == 0x5B || c == 0x7B) {
      final ch = String.fromCharCode(c);
      stack.add(_CFBracket(ch, i, control: c == 0x28 ? pendingControl : null));
      pendingControl = null;
      lineHasCode = true;
      i++;
      return;
    }
    if (c == 0x29 || c == 0x5D || c == 0x7D) {
      _closeBracket(String.fromCharCode(c));
      pendingControl = null;
      lineHasCode = true;
      i++;
      return;
    }
    // Everything else is punctuation/whitespace-like code.
    if (c == 0x23 && lang == _CLang.php && _at(i + 1) == 0x5B) {
      // PHP 8 attribute `#[...]`: not a comment.
      lineHasCode = true;
      i++;
      return;
    }
    pendingControl = null;
    lineHasCode = true;
    i++;
  }

  int _at(int p) => p < n ? s.codeUnitAt(p) : -1;

  void _closeBracket(String ch) {
    final match = ch == ')' ? '(' : (ch == ']' ? '[' : '{');
    if (stack.isEmpty) {
      sink.error('c.bracket', i, 1, _msgKey('unexpectedClose'),
          params: {'char': ch});
      return;
    }
    var idx = -1;
    for (var k = stack.length - 1; k >= 0; k--) {
      if (stack[k].char == match) {
        idx = k;
        break;
      }
    }
    if (idx < 0) {
      sink.error('c.bracket', i, 1, _msgKey('mismatchedBracket'), params: {
        'expected': _closerFor(stack.last.char),
        'found': ch,
      });
      return;
    }
    if (idx != stack.length - 1) {
      sink.error('c.bracket', i, 1, _msgKey('mismatchedBracket'), params: {
        'expected': _closerFor(stack.last.char),
        'found': ch,
      });
      stack.removeRange(idx, stack.length);
      return;
    }
    final entry = stack.removeLast();
    final ctrl = entry.control;
    if (ctrl != null) {
      final p = _skipWsAndComments(i + 1);
      if (p + 1 < n && s.codeUnitAt(p) == 0x3D && s.codeUnitAt(p + 1) == 0x3E) {
        sink.error('c.arrowAfterControl', p, 2, _msgKey('arrowAfterControl'),
            params: {'keyword': ctrl});
      }
    }
  }

  String _closerFor(String opener) =>
      opener == '(' ? ')' : (opener == '[' ? ']' : (opener == '{' ? '}' : '?'));

  int _skipWsAndComments(int p) {
    while (p < n) {
      final c = s.codeUnitAt(p);
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        p++;
        continue;
      }
      if (c == 0x2F && p + 1 < n) {
        final d = s.codeUnitAt(p + 1);
        if (d == 0x2F) {
          p += 2;
          while (p < n && s.codeUnitAt(p) != 0x0A && s.codeUnitAt(p) != 0x0D) {
            p++;
          }
          continue;
        }
        if (d == 0x2A) {
          final end = s.indexOf('*/', p + 2);
          if (end < 0) return n;
          p = end + 2;
          continue;
        }
      }
      break;
    }
    return p;
  }

  // -------------------------------------------------------------------------
  // Preprocessor
  // -------------------------------------------------------------------------

  void _handleDirective() {
    final dirStart = i;
    var p = i + 1;
    while (p < n && (s.codeUnitAt(p) == 0x20 || s.codeUnitAt(p) == 0x09)) {
      p++;
    }
    final wordStart = p;
    while (p < n && _isAsciiLetter(s.codeUnitAt(p))) {
      p++;
    }
    final word = s.substring(wordStart, p);
    // Advance to the end of this logical directive line (support `\` continuation).
    var scan = p;
    while (true) {
      var e = s.indexOf('\n', scan);
      if (e < 0) e = n;
      var last = e - 1;
      while (last >= scan &&
          (s.codeUnitAt(last) == 0x20 ||
              s.codeUnitAt(last) == 0x09 ||
              s.codeUnitAt(last) == 0x0D)) {
        last--;
      }
      if (last >= scan && s.codeUnitAt(last) == 0x5C /* \ */) {
        if (e >= n) {
          scan = n;
          break;
        }
        scan = e + 1;
        continue;
      }
      scan = e;
      break;
    }
    i = scan;
    lineHasCode = false;
    pendingControl = null;

    switch (word) {
      case 'if':
      case 'ifdef':
      case 'ifndef':
        _pre.add(_PreFrame(dirStart, '#$word', List.of(stack)));
        break;
      case 'elif':
      case 'elifdef':
      case 'elifndef':
      case 'else':
        if (_pre.isEmpty) {
          sink.error('preprocessor.unexpected', dirStart, 1 + word.length,
              _msgKey('preprocessorUnexpected'),
              params: {'directive': '#$word'});
        } else {
          final snapshot = _pre.last.snapshot;
          stack
            ..clear()
            ..addAll(snapshot);
        }
        break;
      case 'endif':
        if (_pre.isEmpty) {
          sink.error('preprocessor.unexpected', dirStart, 1 + word.length,
              _msgKey('preprocessorUnexpected'),
              params: {'directive': '#$word'});
        } else {
          _pre.removeLast();
        }
        break;
      default:
        break;
    }
  }

  // -------------------------------------------------------------------------
  // Strings
  // -------------------------------------------------------------------------

  void _normalString(int start, int quote) {
    i++; // opening quote
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C /* \ */) {
        if (i + 1 < n) {
          i += 2;
        } else {
          i = n;
        }
        continue;
      }
      if (c == quote) {
        i++;
        return;
      }
      if (c == 0x0A || c == 0x0D) {
        sink.error('c.string', start, 1, _msgKey('unterminatedString'));
        return;
      }
      i++;
    }
    sink.error('c.string', start, 1, _msgKey('unterminatedString'));
  }

  void _textBlock(int start, int k, {required bool backslashEscapes}) {
    i += k;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (backslashEscapes && c == 0x5C) {
        i += 2;
        continue;
      }
      if (c == 0x22) {
        var run = 0;
        while (i + run < n && s.codeUnitAt(i + run) == 0x22) {
          run++;
        }
        i += run;
        if (run >= k) return;
        continue;
      }
      i++;
    }
    sink.error('c.string', start, 1, _msgKey('unterminatedString'));
  }

  void _verbatimString(int start) {
    // i at opening `"`.
    i++;
    while (i < n) {
      if (s.codeUnitAt(i) == 0x22) {
        if (_at(i + 1) == 0x22) {
          i += 2;
          continue;
        }
        i++;
        return;
      }
      i++;
    }
    sink.error('c.string', start, 1, _msgKey('unterminatedString'));
  }

  bool _tryCppRaw() {
    const prefixes = ['u8R"', 'uR"', 'UR"', 'LR"', 'R"'];
    var prefixLen = 0;
    for (final p in prefixes) {
      if (s.startsWith(p, i)) {
        prefixLen = p.length;
        break;
      }
    }
    if (prefixLen == 0) return false;
    final start = i;
    var p = i + prefixLen;
    final delimStart = p;
    while (p < n) {
      final c = s.codeUnitAt(p);
      if (c == 0x28 /* ( */) break;
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x5C ||
          c == 0x29 || p - delimStart > 16) {
        return false;
      }
      p++;
    }
    if (p >= n) return false;
    final delim = s.substring(delimStart, p);
    final close = ')$delim"';
    final end = s.indexOf(close, p + 1);
    if (end < 0) {
      sink.error('c.string', start, 1, _msgKey('unterminatedString'));
      i = n;
      return true;
    }
    i = end + close.length;
    return true;
  }

  bool _tryCSharpPrefixedString() {
    final start = i;
    var p = i;
    var dollars = 0;
    while (p < n && s.codeUnitAt(p) == 0x24 /* $ */) {
      dollars++;
      p++;
    }
    var verbatim = false;
    if (p < n && s.codeUnitAt(p) == 0x40 /* @ */) {
      verbatim = true;
      p++;
    }
    if (p >= n || s.codeUnitAt(p) != 0x22) return false;
    var q = p;
    while (q < n && s.codeUnitAt(q) == 0x22) {
      q++;
    }
    final run = q - p;
    if (run >= 3) {
      // Raw string literal (optionally interpolated with `$`s).
      _textBlock(start, run, backslashEscapes: false);
      return true;
    }
    if (dollars > 0) {
      _interpolatedString(start, p, verbatim: verbatim);
      return true;
    }
    if (verbatim && dollars == 0) {
      _verbatimStringFrom(start, p);
      return true;
    }
    return false;
  }

  void _verbatimStringFrom(int start, int quotePos) {
    i = quotePos;
    _verbatimString(start);
  }

  /// C# interpolated string (`$"..."`, `$@"..."`, `@$"..."`).
  void _interpolatedString(int start, int quotePos, {required bool verbatim}) {
    if (interpNesting > 32) {
      // Pathological nesting: lex leniently so we never recurse unboundedly.
      i = quotePos + 1;
      while (i < n) {
        final c = s.codeUnitAt(i);
        if (!verbatim && c == 0x5C) {
          i += 2;
          continue;
        }
        if (c == 0x22) {
          if (verbatim && _at(i + 1) == 0x22) {
            i += 2;
            continue;
          }
          i++;
          return;
        }
        i++;
      }
      return;
    }
    interpNesting++;
    i = quotePos + 1;
    var depth = 0;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (depth == 0) {
        if (!verbatim && c == 0x5C) {
          i += 2;
          continue;
        }
        if (c == 0x22) {
          if (verbatim && _at(i + 1) == 0x22) {
            i += 2;
            continue;
          }
          i++;
          interpNesting--;
          return;
        }
        if (!verbatim && (c == 0x0A || c == 0x0D)) {
          sink.error('c.string', start, 1, _msgKey('unterminatedString'));
          interpNesting--;
          return;
        }
        if (c == 0x7B /* { */) {
          if (_at(i + 1) == 0x7B) {
            i += 2;
            continue;
          }
          depth = 1;
          i++;
          continue;
        }
        if (c == 0x7D && _at(i + 1) == 0x7D) {
          i += 2;
          continue;
        }
        i++;
      } else {
        // Inside an interpolation hole: code-like content.
        if (c == 0x22) {
          if (_at(i + 1) == 0x22 && _at(i + 2) == 0x22) {
            var k = 0;
            while (_at(i + k) == 0x22) {
              k++;
            }
            _textBlock(i, k, backslashEscapes: false);
          } else {
            _skipNestedSimpleString();
          }
          continue;
        }
        if (c == 0x40 && _at(i + 1) == 0x22) {
          // Nested verbatim string.
          i++;
          _skipNestedSimpleString(verbatim: true);
          continue;
        }
        if (c == 0x27) {
          i++;
          while (i < n) {
            final d = s.codeUnitAt(i);
            if (d == 0x5C) {
              i += 2;
              continue;
            }
            if (d == 0x27) {
              i++;
              break;
            }
            if (d == 0x0A) break;
            i++;
          }
          continue;
        }
        if (c == 0x2F && _at(i + 1) == 0x2F) {
          i += 2;
          while (i < n && s.codeUnitAt(i) != 0x0A) {
            i++;
          }
          continue;
        }
        if (c == 0x2F && _at(i + 1) == 0x2A) {
          final end = s.indexOf('*/', i + 2);
          if (end < 0) {
            i = n;
            break;
          }
          i = end + 2;
          continue;
        }
        if (c == 0x7B) {
          depth++;
          i++;
          continue;
        }
        if (c == 0x7D) {
          depth--;
          i++;
          continue;
        }
        i++;
      }
    }
    sink.error('c.string', start, 1, _msgKey('unterminatedString'));
    interpNesting--;
  }

  void _skipNestedSimpleString({bool verbatim = false}) {
    // i at opening quote.
    i++;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (!verbatim && c == 0x5C) {
        i += 2;
        continue;
      }
      if (c == 0x22) {
        if (verbatim && _at(i + 1) == 0x22) {
          i += 2;
          continue;
        }
        i++;
        return;
      }
      if (!verbatim && (c == 0x0A || c == 0x0D)) return;
      i++;
    }
  }

  /// PHP heredoc / nowdoc. Returns true when consumed.
  bool _tryPhpHeredoc() {
    final start = i;
    var p = i + 3;
    while (p < n && (s.codeUnitAt(p) == 0x20 || s.codeUnitAt(p) == 0x09)) {
      p++;
    }
    var quote = 0;
    final first = _at(p);
    if (first == 0x27 || first == 0x22) {
      quote = first;
      p++;
    }
    final labelStart = p;
    if (p >= n || !_isIdentStart(s.codeUnitAt(p))) return false;
    while (p < n && _isIdentPart(s.codeUnitAt(p))) {
      p++;
    }
    final label = s.substring(labelStart, p);
    if (quote != 0) {
      if (_at(p) != quote) return false;
      p++;
    }
    // The opener must end the line.
    if (p < n && s.codeUnitAt(p) != 0x0A && s.codeUnitAt(p) != 0x0D) {
      return false;
    }
    // Find a line that starts with the label followed by a non-identifier
    // character.
    var lineStart = p;
    if (lineStart < n && s.codeUnitAt(lineStart) == 0x0D) lineStart++;
    if (lineStart < n && s.codeUnitAt(lineStart) == 0x0A) lineStart++;
    while (lineStart < n) {
      var q = lineStart;
      while (q < n && (s.codeUnitAt(q) == 0x20 || s.codeUnitAt(q) == 0x09)) {
        q++;
      }
      if (s.startsWith(label, q)) {
        final after = q + label.length;
        if (after >= n || !_isIdentPart(s.codeUnitAt(after))) {
          i = after;
          return true;
        }
      }
      final nl = s.indexOf('\n', lineStart);
      if (nl < 0) break;
      lineStart = nl + 1;
    }
    sink.error('c.string', start, 1, _msgKey('unterminatedString'));
    i = n;
    return true;
  }
}

bool _isAsciiLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

bool _isIdentStart(int c) => _isAsciiLetter(c) || c == 0x5F || c > 0x7F;

bool _isIdentPart(int c) => _isIdentStart(c) || (c >= 0x30 && c <= 0x39);
