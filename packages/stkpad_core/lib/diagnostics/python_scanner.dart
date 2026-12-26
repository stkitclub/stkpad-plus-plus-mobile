import 'raw_diagnostic.dart';

/// Lightweight Python scanner.
///
/// Line and indentation aware: tracks bracket/backslash continuations and
/// triple-quoted strings so that only logical-line starts participate in
/// indentation checks. Reports mixed tab/space indentation, missing indented
/// blocks after `:` headers, unexpected indents, dedents that don't match any
/// outer indentation level, unterminated strings, and bracket balance.
void scanPython(String source, RawDiagnosticSink sink) {
  try {
    _PyScanner(source, sink).run();
  } catch (_) {
    // Never let a scanner bug reach the editor.
  }
}

const Set<String> _blockKeywords = {
  'if', 'elif', 'else', 'for', 'while', 'def', 'class', 'try', 'except',
  'finally', 'with', 'match', 'case',
};

class _PyBracket {
  final String char;
  final int offset;
  _PyBracket(this.char, this.offset);
}

class _PyScanner {
  final String s;
  final int n;
  final RawDiagnosticSink sink;

  int i = 0;
  String? triple;
  int tripleStart = 0;
  final List<_PyBracket> brackets = [];
  bool prevBackslash = false;

  final List<int> indents = [0];
  bool expectIndent = false;
  String headerKeyword = '';
  int headerOffset = 0;
  int headerIndent = 0;

  bool stmtOpen = false;
  String stmtKeyword = '';
  int stmtOffset = 0;
  int stmtIndent = 0;

  int lastCode = -1;
  int lastCodePos = 0;

  _PyScanner(this.s, this.sink) : n = s.length;

  bool _isWs(int c) => c == 0x20 || c == 0x09;

  void run() {
    while (i < n) {
      final lineStart = i;
      var lineEnd = s.indexOf('\n', i);
      if (lineEnd < 0) lineEnd = n;
      var contentEnd = lineEnd;
      if (contentEnd > lineStart && s.codeUnitAt(contentEnd - 1) == 0x0D) {
        contentEnd--;
      }

      final wasContinuation = prevBackslash || brackets.isNotEmpty;
      prevBackslash = false;
      final inTripleAtStart = triple != null;

      if (!inTripleAtStart && !wasContinuation) {
        var p = lineStart;
        var width = 0;
        var hasTab = false;
        var hasSpace = false;
        while (p < contentEnd) {
          final c = s.codeUnitAt(p);
          if (c == 0x20) {
            width++;
            hasSpace = true;
            p++;
          } else if (c == 0x09) {
            width = (width ~/ 8 + 1) * 8;
            hasTab = true;
            p++;
          } else {
            break;
          }
        }
        if (p < contentEnd && s.codeUnitAt(p) != 0x23 /* # */) {
          if (hasTab && hasSpace) {
            sink.error('python.indentation', lineStart, p - lineStart,
                'diagnostics.pyMixedIndentation');
          }
          final keyword = _firstWord(p, contentEnd);
          _handleLogicalStart(lineStart, p, width);
          stmtOpen = true;
          stmtKeyword = keyword;
          stmtIndent = width;
          stmtOffset = p;
          lastCode = -1;
          _scanSegment(p, contentEnd);
        }
      } else {
        _scanSegment(lineStart, contentEnd);
      }

      if (stmtOpen && triple == null && brackets.isEmpty && !prevBackslash) {
        stmtOpen = false;
        if (lastCode == 0x3A /* : */ && _blockKeywords.contains(stmtKeyword)) {
          expectIndent = true;
          headerKeyword = stmtKeyword;
          headerOffset = stmtOffset;
          headerIndent = stmtIndent;
        }
      }

      if (lineEnd >= n) {
        i = n;
        break;
      }
      i = lineEnd + 1;
    }

    if (expectIndent) {
      sink.error('python.indentation', headerOffset, headerKeyword.length,
          'diagnostics.pyExpectedIndentedBlock',
          params: {'keyword': headerKeyword});
    }
    if (triple != null) {
      sink.error('python.string', tripleStart, 3,
          'diagnostics.unterminatedString');
    }
    for (final b in brackets) {
      sink.error('python.bracket', b.offset, 1, 'diagnostics.unclosedBracket',
          params: {'char': b.char});
    }
  }

  String _firstWord(int p, int end) {
    var q = p;
    if (q >= end || !_isIdentStart(s.codeUnitAt(q))) return '';
    final start = q;
    q++;
    while (q < end && _isIdentPart(s.codeUnitAt(q))) {
      q++;
    }
    var word = s.substring(start, q);
    if (word == 'async') {
      var r = q;
      while (r < end && _isWs(s.codeUnitAt(r))) {
        r++;
      }
      if (r < end && _isIdentStart(s.codeUnitAt(r))) {
        final nextStart = r;
        r++;
        while (r < end && _isIdentPart(s.codeUnitAt(r))) {
          r++;
        }
        word = s.substring(nextStart, r);
      }
    }
    return word;
  }

  void _handleLogicalStart(int lineStart, int codeStart, int width) {
    var handled = false;
    if (expectIndent) {
      if (width <= headerIndent) {
        sink.error('python.indentation', headerOffset, headerKeyword.length,
            'diagnostics.pyExpectedIndentedBlock',
            params: {'keyword': headerKeyword});
        expectIndent = false;
      } else {
        indents.add(width);
        expectIndent = false;
        handled = true;
      }
    }
    if (handled) return;
    final top = indents.last;
    if (width > top) {
      sink.error('python.indentation', lineStart, codeStart - lineStart,
          'diagnostics.pyUnexpectedIndent');
      indents.add(width);
    } else if (width < top) {
      while (indents.length > 1 && indents.last > width) {
        indents.removeLast();
      }
      if (indents.last != width) {
        sink.error('python.indentation', lineStart, codeStart - lineStart,
            'diagnostics.pyUnmatchedDedent');
        indents.add(width);
      }
    }
  }

  void _scanSegment(int start, int end) {
    var p = start;
    while (p < end) {
      final c = s.codeUnitAt(p);
      if (triple != null) {
        final q = s.codeUnitAt(tripleStart);
        if (c == 0x5C) {
          p += 2;
          continue;
        }
        if (c == q &&
            p + 2 < end &&
            s.codeUnitAt(p + 1) == q &&
            s.codeUnitAt(p + 2) == q) {
          lastCode = q;
          lastCodePos = p + 2;
          triple = null;
          p += 3;
          continue;
        }
        p++;
        continue;
      }
      if (c == 0x23 /* # */) {
        break;
      }
      if (c == 0x27 || c == 0x22) {
        if (p + 2 < end &&
            s.codeUnitAt(p + 1) == c &&
            s.codeUnitAt(p + 2) == c) {
          triple = String.fromCharCodes([c, c, c]);
          tripleStart = p;
          p += 3;
          continue;
        }
        final strStart = p;
        p++;
        var closed = false;
        while (p < end) {
          final ch = s.codeUnitAt(p);
          if (ch == 0x5C) {
            p += 2;
            continue;
          }
          if (ch == c) {
            p++;
            closed = true;
            break;
          }
          p++;
        }
        if (p > end) p = end;
        if (!closed) {
          sink.error('python.string', strStart, 1,
              'diagnostics.unterminatedString');
        }
        lastCode = c;
        lastCodePos = strStart;
        continue;
      }
      if (c == 0x28 || c == 0x5B || c == 0x7B) {
        brackets.add(_PyBracket(String.fromCharCode(c), p));
        lastCode = c;
        lastCodePos = p;
        p++;
        continue;
      }
      if (c == 0x29 || c == 0x5D || c == 0x7D) {
        _closeBracket(String.fromCharCode(c), p);
        lastCode = c;
        lastCodePos = p;
        p++;
        continue;
      }
      if (c == 0x5C /* \ */) {
        var q = p + 1;
        while (q < end && _isWs(s.codeUnitAt(q))) {
          q++;
        }
        if (q >= end) {
          prevBackslash = true;
          lastCode = 0x5C;
          lastCodePos = p;
          p = end;
          break;
        }
        lastCode = c;
        lastCodePos = p;
        p++;
        continue;
      }
      if (_isWs(c)) {
        p++;
        continue;
      }
      if (_isIdentStart(c) || (c >= 0x30 && c <= 0x39)) {
        while (p < end) {
          final ch = s.codeUnitAt(p);
          if (_isIdentPart(ch) || ch == 0x2E) {
            p++;
          } else {
            break;
          }
        }
        lastCode = s.codeUnitAt(p - 1);
        lastCodePos = p - 1;
        continue;
      }
      lastCode = c;
      lastCodePos = p;
      p++;
    }
  }

  void _closeBracket(String ch, int at) {
    final match = ch == ')' ? '(' : (ch == ']' ? '[' : '{');
    if (brackets.isEmpty) {
      sink.error('python.bracket', at, 1, 'diagnostics.unexpectedClose',
          params: {'char': ch});
      return;
    }
    var idx = -1;
    for (var k = brackets.length - 1; k >= 0; k--) {
      if (brackets[k].char == match) {
        idx = k;
        break;
      }
    }
    if (idx < 0) {
      sink.error('python.bracket', at, 1, 'diagnostics.mismatchedBracket',
          params: {
            'expected': _closerFor(brackets.last.char),
            'found': ch,
          });
      return;
    }
    if (idx != brackets.length - 1) {
      sink.error('python.bracket', at, 1, 'diagnostics.mismatchedBracket',
          params: {
            'expected': _closerFor(brackets.last.char),
            'found': ch,
          });
      brackets.removeRange(idx, brackets.length);
      return;
    }
    brackets.removeLast();
  }

  String _closerFor(String opener) =>
      opener == '(' ? ')' : (opener == '[' ? ']' : (opener == '{' ? '}' : '?'));
}

bool _isAsciiLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

bool _isIdentStart(int c) => _isAsciiLetter(c) || c == 0x5F || c > 0x7F;

bool _isIdentPart(int c) => _isIdentStart(c) || (c >= 0x30 && c <= 0x39);
