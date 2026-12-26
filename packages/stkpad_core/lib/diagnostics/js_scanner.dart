import 'raw_diagnostic.dart';

/// Lightweight JavaScript / TypeScript scanner.
///
/// Checks bracket balance (including `${...}` template expressions), block
/// comments, string and template literals, regex-vs-division disambiguation,
/// and the `if (x) => ...` / `if => ...` mistake. Valid code produces nothing.
void scanJs(String source, RawDiagnosticSink sink) {
  try {
    // JSX / TSX mixes markup text with code; a plain JS lexer cannot reason
    // about apostrophes in text nodes, so we stay silent for JSX-looking files.
    if (_looksLikeJsx(source)) return;
    _JsScanner(source, sink).run();
  } catch (_) {
    // Never let a scanner bug reach the editor.
  }
}

bool _looksLikeJsx(String s) {
  if (!s.contains('<')) return false;
  if (RegExp(r'</[A-Za-z][A-Za-z0-9_.:-]*\s*>').hasMatch(s)) return true;
  if (RegExp(r'<[A-Z][A-Za-z0-9_.$]*[\s/>]').hasMatch(s)) return true;
  if (RegExp(r'<[a-z][a-z0-9-]*\s+[A-Za-z_:][\w:.-]*\s*=\s*[{"\x27]')
      .hasMatch(s)) {
    return true;
  }
  if (RegExp(r'<[a-z][a-z0-9-]*\s*/>').hasMatch(s)) return true;
  return false;
}

const Set<String> _regexAllowedAfterWords = {
  'return', 'typeof', 'instanceof', 'in', 'of', 'new', 'delete', 'void',
  'throw', 'case', 'do', 'else', 'yield', 'await', 'default', 'extends',
};
const Set<String> _controlWords = {'if', 'while', 'for', 'switch', 'catch', 'with'};

class _JsBracket {
  final String char;
  final int offset;
  final String? control;
  final bool template;
  _JsBracket(this.char, this.offset, {this.control, this.template = false});
}

String _closerFor(String opener) {
  switch (opener) {
    case '(':
      return ')';
    case '[':
      return ']';
    case '{':
      return '}';
    default:
      return '?';
  }
}

class _JsScanner {
  final String s;
  final int n;
  final RawDiagnosticSink sink;
  final List<_JsBracket> stack = [];
  int i = 0;
  bool expectRegex = true;
  String? pendingControl;
  int templateStart = 0;

  _JsScanner(this.s, this.sink) : n = s.length;

  int _at(int p) => p < n ? s.codeUnitAt(p) : -1;

  void run() {
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D ||
          c == 0x0B || c == 0x0C) {
        i++;
        continue;
      }
      // Comments / regex / division.
      if (c == 0x2F /* / */ && i + 1 < n) {
        final d = s.codeUnitAt(i + 1);
        if (d == 0x2F) {
          i += 2;
          while (i < n) {
            final e = s.codeUnitAt(i);
            if (e == 0x0A || e == 0x0D) break;
            i++;
          }
          continue;
        }
        if (d == 0x2A) {
          final start = i;
          final end = s.indexOf('*/', i + 2);
          if (end < 0) {
            sink.error('js.comment', start, 2, 'diagnostics.unterminatedComment');
            i = n;
          } else {
            i = end + 2;
          }
          continue;
        }
        if (expectRegex && _tryRegex()) continue;
      }
      if (c == 0x27 || c == 0x22 /* ' or " */) {
        _scanString(c);
        expectRegex = false;
        pendingControl = null;
        continue;
      }
      if (c == 0x60 /* ` */) {
        templateStart = i;
        i++;
        _scanTemplate();
        continue;
      }
      if (_isIdentStart(c)) {
        final start = i;
        i++;
        while (i < n && _isIdentPart(s.codeUnitAt(i))) {
          i++;
        }
        final word = s.substring(start, i);
        if (_controlWords.contains(word)) {
          pendingControl = word;
          expectRegex = true;
          // `if =>` / `while =>` without a parenthesised condition.
          final p = _skipWsAndCommentsFrom(i);
          if (p + 1 < n &&
              s.codeUnitAt(p) == 0x3D &&
              s.codeUnitAt(p + 1) == 0x3E) {
            sink.error('js.arrowAfterControl', p, 2,
                'diagnostics.arrowAfterControl', params: {'keyword': word});
          }
        } else if (_regexAllowedAfterWords.contains(word)) {
          expectRegex = true;
          pendingControl = null;
        } else {
          expectRegex = false;
          pendingControl = null;
        }
        continue;
      }
      if (c >= 0x30 && c <= 0x39) {
        i++;
        while (i < n && _isNumberChar(s.codeUnitAt(i))) {
          i++;
        }
        expectRegex = false;
        pendingControl = null;
        continue;
      }
      if (c == 0x28 || c == 0x5B || c == 0x7B /* ( [ { */) {
        final ch = String.fromCharCode(c);
        stack.add(_JsBracket(ch, i, control: c == 0x28 ? pendingControl : null));
        pendingControl = null;
        expectRegex = c == 0x7B;
        i++;
        continue;
      }
      if (c == 0x29 || c == 0x5D || c == 0x7D /* ) ] } */) {
        if (c == 0x7D && stack.isNotEmpty && stack.last.template) {
          stack.removeLast();
          i++;
          _scanTemplate();
          continue;
        }
        final ch = String.fromCharCode(c);
        _closeBracket(ch);
        expectRegex = false;
        pendingControl = null;
        i++;
        continue;
      }
      // Punctuation / operators.
      pendingControl = null;
      if ((c == 0x2B || c == 0x2D) && _at(i + 1) == c) {
        // ++ / --
        expectRegex = false;
        i += 2;
        continue;
      }
      if (c == 0x2E /* . */) {
        expectRegex = false;
        i++;
        continue;
      }
      expectRegex = true;
      i++;
    }
    for (final b in stack) {
      sink.error('js.bracket', b.offset, 1, 'diagnostics.unclosedBracket',
          params: {'char': b.char});
    }
  }

  void _closeBracket(String ch) {
    final match = ch == ')' ? '(' : (ch == ']' ? '[' : '{');
    if (stack.isEmpty) {
      sink.error('js.bracket', i, 1, 'diagnostics.unexpectedClose',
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
      sink.error('js.bracket', i, 1, 'diagnostics.mismatchedBracket',
          params: {'expected': _closerFor(stack.last.char), 'found': ch});
      return;
    }
    if (idx != stack.length - 1) {
      sink.error('js.bracket', i, 1, 'diagnostics.mismatchedBracket',
          params: {'expected': _closerFor(stack.last.char), 'found': ch});
      stack.removeRange(idx, stack.length);
      return;
    }
    final entry = stack.removeLast();
    final ctrl = entry.control;
    if (ctrl != null) {
      final p = _skipWsAndCommentsFrom(i + 1);
      if (p + 1 < n &&
          s.codeUnitAt(p) == 0x3D &&
          s.codeUnitAt(p + 1) == 0x3E) {
        sink.error('js.arrowAfterControl', p, 2,
            'diagnostics.arrowAfterControl', params: {'keyword': ctrl});
      }
    }
  }

  bool _tryRegex() {
    // i is at '/', which is not '//' or '/*'.
    var j = i + 1;
    var inClass = false;
    while (j < n) {
      final c = s.codeUnitAt(j);
      if (c == 0x5C /* \ */) {
        j += 2;
        continue;
      }
      if (c == 0x0A || c == 0x0D) return false;
      if (c == 0x5B) {
        inClass = true;
        j++;
        continue;
      }
      if (c == 0x5D) {
        inClass = false;
        j++;
        continue;
      }
      if (c == 0x2F && !inClass) {
        j++;
        while (j < n && _isAsciiLetter(s.codeUnitAt(j))) {
          j++;
        }
        i = j;
        expectRegex = false;
        pendingControl = null;
        return true;
      }
      j++;
    }
    return false;
  }

  void _scanString(int quote) {
    final start = i;
    i++;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C /* \ */) {
        i += 2;
        continue;
      }
      if (c == quote) {
        i++;
        return;
      }
      if (c == 0x0A || c == 0x0D) {
        sink.error('js.string', start, 1, 'diagnostics.unterminatedString');
        return;
      }
      i++;
    }
    sink.error('js.string', start, 1, 'diagnostics.unterminatedString');
  }

  void _scanTemplate() {
    // i points just after the opening backtick or after `}` of `${...}`.
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C /* \ */) {
        i += 2;
        continue;
      }
      if (c == 0x60 /* ` */) {
        i++;
        expectRegex = false;
        pendingControl = null;
        return;
      }
      if (c == 0x24 && _at(i + 1) == 0x7B /* ${ */) {
        stack.add(_JsBracket('{', i, template: true));
        i += 2;
        expectRegex = true;
        pendingControl = null;
        return;
      }
      i++;
    }
    sink.error('js.string', templateStart, 1, 'diagnostics.unterminatedString');
  }

  int _skipWsAndCommentsFrom(int p) {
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
          while (p < n) {
            final e = s.codeUnitAt(p);
            if (e == 0x0A || e == 0x0D) break;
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
}

bool _isAsciiLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

bool _isIdentStart(int c) => _isAsciiLetter(c) || c == 0x5F || c == 0x24 || c > 0x7F;

bool _isIdentPart(int c) => _isIdentStart(c) || (c >= 0x30 && c <= 0x39);

bool _isNumberChar(int c) =>
    _isIdentPart(c) || c == 0x2E || c == 0x5F;
