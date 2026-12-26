import 'raw_diagnostic.dart';

/// Lightweight SQL scanner.
///
/// Errors: bracket balance, nested block comments, unclosed string literals
/// and quoted identifiers. Warnings: `SELECT` with a column list but no
/// `FROM` clause (only when the select list clearly names columns or `*`, so
/// literal-only selects such as `SELECT 1` or `SELECT now()` stay silent).
void scanSql(String source, RawDiagnosticSink sink) {
  try {
    _SqlScanner(source, sink).run();
  } catch (_) {
    // Never let a scanner bug reach the editor.
  }
}

const Set<String> _sqlClauseKeywords = {
  'where', 'group', 'order', 'having', 'limit', 'offset', 'union', 'intersect',
  'except', 'into', 'window', 'qualify', 'fetch', 'for', 'returning', 'values',
};

const Set<String> _sqlNonColumnWords = {
  'distinct', 'all', 'as', 'and', 'or', 'not', 'null', 'true', 'false', 'case',
  'when', 'then', 'else', 'end', 'is', 'in', 'like', 'ilike', 'between',
  'escape', 'collate', 'interval', 'current_date', 'current_time',
  'current_timestamp', 'current_user', 'exists', 'cast', 'try_cast', 'convert',
  'extract', 'default', 'select',
};

class _SqlBracket {
  final String char;
  final int offset;
  _SqlBracket(this.char, this.offset);
}

class _SqlScanner {
  final String s;
  final int n;
  final RawDiagnosticSink sink;
  final List<_SqlBracket> stack = [];
  int i = 0;

  // Statement tracking.
  bool stmtHasToken = false;
  String? firstWord;
  int firstWordOffset = 0;
  int firstWordLength = 0;
  bool fromSeen = false;
  bool builtinList = false;
  String? pendingIdent;
  bool afterAs = false;
  bool expectSelect = false;
  String lastTokenKind = 'start';

  _SqlScanner(this.s, this.sink) : n = s.length;

  int _at(int p) => p < n ? s.codeUnitAt(p) : -1;

  void run() {
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        i++;
        continue;
      }
      // Line comment.
      if (c == 0x2D && _at(i + 1) == 0x2D) {
        i += 2;
        while (i < n && s.codeUnitAt(i) != 0x0A && s.codeUnitAt(i) != 0x0D) {
          i++;
        }
        continue;
      }
      // Nested block comment.
      if (c == 0x2F && _at(i + 1) == 0x2A) {
        final start = i;
        var depth = 1;
        i += 2;
        while (i < n && depth > 0) {
          if (s.codeUnitAt(i) == 0x2F && _at(i + 1) == 0x2A) {
            depth++;
            i += 2;
          } else if (s.codeUnitAt(i) == 0x2A && _at(i + 1) == 0x2F) {
            depth--;
            i += 2;
          } else {
            i++;
          }
        }
        if (depth > 0) {
          sink.error('sql.comment', start, 2, 'diagnostics.unterminatedComment');
        }
        continue;
      }
      // String literal.
      if (c == 0x27) {
        _onStringStart();
        _scanQuoted(0x27, 'sql.string', 'diagnostics.unterminatedString',
            doubledEscape: true);
        lastTokenKind = 'string';
        continue;
      }
      // Quoted identifiers.
      if (c == 0x22 || c == 0x60) {
        _onStringStart();
        _scanQuoted(c, 'sql.identifier',
            'diagnostics.sqlUnterminatedIdentifier',
            doubledEscape: true);
        lastTokenKind = 'identifier';
        continue;
      }
      // Identifiers / keywords.
      if (_isWordStart(c)) {
        final start = i;
        i++;
        while (i < n && _isWordPart(s.codeUnitAt(i))) {
          i++;
        }
        _onWord(s.substring(start, i), start);
        continue;
      }
      // Numbers.
      if (c >= 0x30 && c <= 0x39) {
        _onOtherToken('number');
        while (i < n) {
          final d = s.codeUnitAt(i);
          if ((d >= 0x30 && d <= 0x39) ||
              (d >= 0x41 && d <= 0x5A) ||
              (d >= 0x61 && d <= 0x7A) ||
              d == 0x2E ||
              d == 0x5F) {
            i++;
          } else {
            break;
          }
        }
        continue;
      }
      // Punctuation.
      if (c == 0x28 || c == 0x5B) {
        // `(` right after an identifier means a function call, not a column.
        pendingIdent = null;
        stack.add(_SqlBracket(String.fromCharCode(c), i));
        lastTokenKind = 'punct';
        i++;
        continue;
      }
      if (c == 0x29 || c == 0x5D) {
        _closeBracket(String.fromCharCode(c));
        if (stack.isEmpty) {
          lastTokenKind = 'punct';
        } else {
          lastTokenKind = 'punct';
        }
        i++;
        continue;
      }
      if (stack.isEmpty) {
        if (c == 0x2C /* , */) {
          _finalizePending();
          lastTokenKind = 'comma';
          i++;
          continue;
        }
        if (c == 0x2A /* * */) {
          if (pendingIdent != null) {
            _finalizePending();
          } else if (lastTokenKind == 'start' || lastTokenKind == 'comma' ||
              lastTokenKind == 'select') {
            builtinList = true;
          }
          lastTokenKind = 'star';
          i++;
          continue;
        }
        if (c == 0x2E /* . */) {
          // Part of a qualified name: keep (or set again by the next word)
          // the pending identifier.
          lastTokenKind = 'dot';
          i++;
          continue;
        }
        if (c == 0x3B /* ; */) {
          _finalizePending();
          _finishStatement();
          i++;
          continue;
        }
      }
      _onOtherToken('punct');
      i++;
    }
    _finalizePending();
    _finishStatement();
    for (final b in stack) {
      sink.error('sql.bracket', b.offset, 1, 'diagnostics.unclosedBracket',
          params: {'char': b.char});
    }
  }

  void _onStringStart() {
    _finalizePending();
  }

  void _onOtherToken(String kind) {
    _finalizePending();
    lastTokenKind = kind;
  }

  void _scanQuoted(int quote, String ruleId, String messageKey,
      {required bool doubledEscape}) {
    final start = i;
    i++;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == quote) {
        if (doubledEscape && _at(i + 1) == quote) {
          i += 2;
          continue;
        }
        i++;
        return;
      }
      i++;
    }
    sink.error(ruleId, start, 1, messageKey);
  }

  void _onWord(String raw, int offset) {
    final lower = raw.toLowerCase();
    if (expectSelect) {
      if (lower == 'all' || lower == 'distinct') {
        // `UNION ALL SELECT` / `UNION DISTINCT SELECT`.
        return;
      }
      if (lower == 'select') {
        firstWord = 'select';
        firstWordOffset = offset;
        firstWordLength = raw.length;
        fromSeen = false;
        builtinList = false;
        pendingIdent = null;
        afterAs = false;
        expectSelect = false;
        lastTokenKind = 'select';
        return;
      }
      expectSelect = false;
    }
    if (!stmtHasToken) {
      stmtHasToken = true;
      firstWord = lower;
      firstWordOffset = offset;
      firstWordLength = raw.length;
      lastTokenKind = lower == 'select' ? 'select' : 'word';
      return;
    }
    _finalizePending();
    if (firstWord == 'select' && !fromSeen) {
      if (lower == 'from') {
        fromSeen = true;
        afterAs = false;
        lastTokenKind = 'word';
        return;
      }
      if (_sqlClauseKeywords.contains(lower)) {
        if (lower == 'union' || lower == 'intersect' || lower == 'except') {
          expectSelect = true;
        }
        afterAs = false;
        lastTokenKind = 'word';
        return;
      }
      if (afterAs) {
        // Alias after AS is not a column reference.
        afterAs = false;
        lastTokenKind = 'word';
        return;
      }
      if (lower == 'as') {
        afterAs = true;
        lastTokenKind = 'word';
        return;
      }
      if (!_sqlNonColumnWords.contains(lower)) {
        pendingIdent = lower;
        lastTokenKind = 'word';
        return;
      }
    }
    lastTokenKind = 'word';
  }

  void _finalizePending() {
    if (pendingIdent != null) {
      builtinList = true;
      pendingIdent = null;
    }
  }

  void _finishStatement() {
    if (firstWord == 'select' && !fromSeen && builtinList) {
      sink.warning('sql.selectMissingFrom', firstWordOffset, firstWordLength,
          'diagnostics.sqlSelectMissingFrom');
    }
    stmtHasToken = false;
    firstWord = null;
    fromSeen = false;
    builtinList = false;
    pendingIdent = null;
    afterAs = false;
    expectSelect = false;
    lastTokenKind = 'start';
  }

  void _closeBracket(String ch) {
    final match = ch == ')' ? '(' : '[';
    if (stack.isEmpty) {
      sink.error('sql.bracket', i, 1, 'diagnostics.unexpectedClose',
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
      sink.error('sql.bracket', i, 1, 'diagnostics.mismatchedBracket', params: {
        'expected': stack.last.char == '(' ? ')' : ']',
        'found': ch,
      });
      return;
    }
    if (idx != stack.length - 1) {
      sink.error('sql.bracket', i, 1, 'diagnostics.mismatchedBracket', params: {
        'expected': stack.last.char == '(' ? ')' : ']',
        'found': ch,
      });
    }
    stack.removeRange(idx, stack.length);
  }
}

bool _isAsciiLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

bool _isWordStart(int c) => _isAsciiLetter(c) || c == 0x5F || c > 0x7F;

bool _isWordPart(int c) =>
    _isWordStart(c) || (c >= 0x30 && c <= 0x39) || c == 0x24;
