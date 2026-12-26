import 'raw_diagnostic.dart';

/// Lightweight CSS scanner: block/comment/string balance and block at-rules.
void scanCss(String source, RawDiagnosticSink sink) {
  try {
    _CssScanner(source, sink).run();
  } catch (_) {
    // Never let a scanner bug reach the editor.
  }
}

/// At-rules that must be followed by a `{ ... }` block.
const Set<String> _blockAtRules = {
  'media', 'supports', 'keyframes', '-webkit-keyframes', '-moz-keyframes',
  '-o-keyframes', 'font-face', 'page', 'container', 'scope', 'starting-style',
  'view-transition', 'position-try', 'counter-style', 'font-feature-values',
  'font-palette-values', 'property', 'document', 'viewport', '-ms-viewport',
  'top-left-corner', 'top-left', 'top-center', 'top-right', 'top-right-corner',
  'bottom-left-corner', 'bottom-left', 'bottom-center', 'bottom-right',
  'bottom-right-corner', 'left-top', 'left-middle', 'left-bottom',
  'right-top', 'right-middle', 'right-bottom',
};

class _CssBracket {
  final String char;
  final int offset;
  _CssBracket(this.char, this.offset);
}

class _CssScanner {
  final String s;
  final int n;
  final RawDiagnosticSink sink;
  final List<_CssBracket> stack = [];
  int i = 0;

  _CssScanner(this.s, this.sink) : n = s.length;

  int _at(int p) => p < n ? s.codeUnitAt(p) : -1;

  void run() {
    while (i < n) {
      final c = s.codeUnitAt(i);
      // Comments.
      if (c == 0x2F && _at(i + 1) == 0x2A) {
        final start = i;
        final end = s.indexOf('*/', i + 2);
        if (end < 0) {
          sink.error('css.comment', start, 2, 'diagnostics.unterminatedComment');
          i = n;
        } else {
          i = end + 2;
        }
        continue;
      }
      // Strings.
      if (c == 0x22 || c == 0x27) {
        _scanString(c);
        continue;
      }
      // Escaped character in an identifier / selector.
      if (c == 0x5C) {
        i += 2;
        continue;
      }
      if (c == 0x28 || c == 0x5B || c == 0x7B) {
        stack.add(_CssBracket(String.fromCharCode(c), i));
        i++;
        continue;
      }
      if (c == 0x29 || c == 0x5D || c == 0x7D) {
        _closeBracket(String.fromCharCode(c));
        i++;
        continue;
      }
      if (c == 0x40 /* @ */) {
        final start = i;
        var p = i + 1;
        while (p < n) {
          final d = s.codeUnitAt(p);
          if ((d >= 0x41 && d <= 0x5A) ||
              (d >= 0x61 && d <= 0x7A) ||
              (d >= 0x30 && d <= 0x39) ||
              d == 0x2D ||
              d == 0x5F) {
            p++;
          } else {
            break;
          }
        }
        final name = s.substring(i + 1, p);
        if (_blockAtRules.contains(name.toLowerCase())) {
          if (_findAtRuleTerminator(p) != 1) {
            sink.error('css.atRule', start, p - start, 'diagnostics.cssAtRule',
                params: {'name': name});
          }
        }
        i = p;
        continue;
      }
      i++;
    }
    for (final b in stack) {
      sink.error('css.bracket', b.offset, 1, 'diagnostics.unclosedBracket',
          params: {'char': b.char});
    }
  }

  void _scanString(int quote) {
    final start = i;
    i++;
    var closed = false;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C /* \ */) {
        i += 2;
        continue;
      }
      if (c == quote) {
        i++;
        closed = true;
        break;
      }
      if (c == 0x0A || c == 0x0D) break;
      i++;
    }
    if (!closed) {
      sink.error('css.string', start, 1, 'diagnostics.unterminatedString');
    }
  }

  /// Returns 1 when the at-rule is followed by a `{` block before any `;`/`}`.
  int _findAtRuleTerminator(int from) {
    var p = from;
    while (p < n) {
      final c = s.codeUnitAt(p);
      if (c == 0x2F && _at(p + 1) == 0x2A) {
        final end = s.indexOf('*/', p + 2);
        if (end < 0) return 0;
        p = end + 2;
        continue;
      }
      if (c == 0x22 || c == 0x27) {
        final quote = c;
        p++;
        while (p < n) {
          final d = s.codeUnitAt(p);
          if (d == 0x5C) {
            p += 2;
            continue;
          }
          if (d == quote) {
            p++;
            break;
          }
          if (d == 0x0A || d == 0x0D) break;
          p++;
        }
        continue;
      }
      if (c == 0x28) {
        // Skip a parenthesised condition (for example `(min-width: 600px)`).
        var depth = 1;
        p++;
        while (p < n && depth > 0) {
          final d = s.codeUnitAt(p);
          if (d == 0x5C) {
            p += 2;
            continue;
          }
          if (d == 0x28) depth++;
          if (d == 0x29) depth--;
          p++;
        }
        continue;
      }
      if (c == 0x7B) return 1;
      if (c == 0x3B || c == 0x7D) return 0;
      p++;
    }
    return 0;
  }

  void _closeBracket(String ch) {
    final match = ch == ')' ? '(' : (ch == ']' ? '[' : '{');
    if (stack.isEmpty) {
      sink.error('css.bracket', i, 1, 'diagnostics.unexpectedClose',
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
      sink.error('css.bracket', i, 1, 'diagnostics.mismatchedBracket', params: {
        'expected': _closerFor(stack.last.char),
        'found': ch,
      });
      return;
    }
    if (idx != stack.length - 1) {
      sink.error('css.bracket', i, 1, 'diagnostics.mismatchedBracket', params: {
        'expected': _closerFor(stack.last.char),
        'found': ch,
      });
    }
    stack.removeRange(idx, stack.length);
  }

  String _closerFor(String opener) =>
      opener == '(' ? ')' : (opener == '[' ? ']' : (opener == '{' ? '}' : '?'));
}
