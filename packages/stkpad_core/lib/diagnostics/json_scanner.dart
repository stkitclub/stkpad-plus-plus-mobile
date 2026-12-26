import 'diagnostic.dart';
import 'raw_diagnostic.dart';

/// JSON / JSONC syntax scanner.
///
/// Hand-written recursive-descent parser that never throws and always makes
/// progress. It reports precise errors (missing colon/comma, invalid numbers,
/// bad escapes, raw control characters, unexpected end) and warnings for
/// duplicate keys. In [jsonc] mode `//` and `/* */` comments are accepted;
/// otherwise they are reported as errors with a "remove comment" quick fix.
void scanJson(String source, RawDiagnosticSink sink, {bool jsonc = false}) {
  try {
    _JsonScanner(source, sink, jsonc: jsonc).run();
  } catch (_) {
    // Defensive: a scanner bug must never crash the editor.
  }
}

const int _maxJsonDepth = 128;

class _JsonScanner {
  final String s;
  final int n;
  final RawDiagnosticSink sink;
  final bool jsonc;
  int i = 0;
  bool aborted = false;

  _JsonScanner(this.s, this.sink, {required this.jsonc}) : n = s.length;

  void run() {
    _skipWs();
    if (i >= n) {
      sink.error('json.unexpectedEnd', 0, 0, 'diagnostics.jsonUnexpectedEnd');
      return;
    }
    _parseValue(0);
    if (aborted) return;
    _skipWs();
    if (i < n) {
      final token = _tokenPreview(i);
      sink.error('json.trailingContent', i, (n - i).clamp(0, 12),
          'diagnostics.jsonTrailingContent', params: {'token': token});
    }
  }

  String _tokenPreview(int from) {
    final raw = s.substring(from, n > from + 12 ? from + 12 : n).trim();
    final firstLine = raw.split(RegExp(r'\r?\n')).first.trim();
    return firstLine.isEmpty ? s[from] : firstLine;
  }

  bool _skipWs() {
    var skipped = false;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
        i++;
        skipped = true;
        continue;
      }
      if (c == 0x2F && i + 1 < n) {
        final d = s.codeUnitAt(i + 1);
        if (d == 0x2F) {
          // Line comment.
          final start = i;
          i += 2;
          while (i < n && s.codeUnitAt(i) != 0x0A && s.codeUnitAt(i) != 0x0D) {
            i++;
          }
          if (!jsonc) _reportComment(start, i);
          skipped = true;
          continue;
        }
        if (d == 0x2A) {
          final start = i;
          i += 2;
          var closed = false;
          while (i + 1 < n) {
            if (s.codeUnitAt(i) == 0x2A && s.codeUnitAt(i + 1) == 0x2F) {
              i += 2;
              closed = true;
              break;
            }
            i++;
          }
          if (!closed) i = n;
          if (!jsonc) {
            _reportComment(start, closed ? i : start + 2);
            if (!closed) {
              sink.error('json.unterminatedComment', start, 2,
                  'diagnostics.unterminatedComment');
            }
          }
          skipped = true;
          continue;
        }
      }
      break;
    }
    return skipped;
  }

  void _reportComment(int start, int end) {
    sink.error(
      'json.commentNotAllowed',
      start,
      (end - start).clamp(2, 1 << 20),
      'diagnostics.jsonCommentNotAllowed',
      fix: DiagnosticFix('diagnostics.fix.removeComment', [
        DiagnosticEdit(start, end - start, ''),
      ]),
    );
  }

  void _parseValue(int depth) {
    if (aborted) return;
    _skipWs();
    if (i >= n) {
      sink.error('json.unexpectedEnd', n, 0, 'diagnostics.jsonUnexpectedEnd');
      return;
    }
    final c = s.codeUnitAt(i);
    if (c == 0x7B) {
      _parseObject(depth + 1);
    } else if (c == 0x5B) {
      _parseArray(depth + 1);
    } else if (c == 0x22) {
      _parseString();
    } else if (c == 0x2D || (c >= 0x30 && c <= 0x39)) {
      _parseNumber();
    } else if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) {
      // `true`/`false`/`null` or a misspelled/uppercase literal (`True`,
      // `undefined`, `NaN`, ...).
      _parseLiteral();
    } else if (c == 0x7D || c == 0x5D) {
      sink.error('json.expectedValue', i, 1, 'diagnostics.jsonExpectedValue',
          params: {'token': String.fromCharCode(c)});
      i++;
    } else if (c == 0x27) {
      sink.error('json.expectedValue', i, 1, 'diagnostics.jsonExpectedValue',
          params: {'token': "'"});
      i++;
      _skipSingleQuoted();
    } else if (c == 0x2B || c == 0x2E) {
      _parseInvalidNumber();
    } else {
      final token = String.fromCharCode(c);
      sink.error('json.expectedValue', i, 1, 'diagnostics.jsonExpectedValue',
          params: {'token': token});
      i++;
    }
  }

  void _skipSingleQuoted() {
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x5C) {
        i += 2;
        continue;
      }
      i++;
      if (c == 0x27) return;
      if (c == 0x0A || c == 0x0D) return;
    }
  }

  void _tooDeep(int depth) {
    sink.error('json.tooDeeplyNested', i, 1, 'diagnostics.tooDeeplyNested',
        params: {'limit': '$depth'});
    aborted = true;
  }

  void _parseObject(int depth) {
    if (depth > _maxJsonDepth) {
      _tooDeep(_maxJsonDepth);
      return;
    }
    final openOffset = i;
    i++; // {
    final keys = <String>{};
    _skipWs();
    if (i >= n) {
      sink.error('json.unexpectedEnd', n, 0, 'diagnostics.jsonUnexpectedEnd');
      return;
    }
    if (s.codeUnitAt(i) == 0x7D) {
      i++;
      return;
    }
    while (i < n && !aborted) {
      _skipWs();
      if (i >= n) break;
      if (s.codeUnitAt(i) != 0x22) {
        if (s.codeUnitAt(i) == 0x7D) {
          i++;
          return;
        }
        final token = _tokenAt(i);
        sink.error('json.expectedKey', i, 1, 'diagnostics.jsonExpectedKey',
            params: {'token': token});
        // Recovery: skip until a quote, `,`, `}` or EOF so we don't spin.
        while (i < n) {
          final c = s.codeUnitAt(i);
          if (c == 0x22 || c == 0x2C || c == 0x7D) break;
          i++;
        }
        if (i < n && s.codeUnitAt(i) == 0x22) {
          // fall through to parse the key
        } else {
          if (i < n && s.codeUnitAt(i) == 0x2C) {
            i++;
            continue;
          }
          if (i < n) i++; // closing brace
          return;
        }
      }
      final keyStart = i;
      final key = _parseString(returnRaw: true);
      if (key != null) {
        if (!keys.add(key)) {
          sink.warning('json.duplicateKey', keyStart, i - keyStart,
              'diagnostics.jsonDuplicateKey',
              params: {'key': key});
        }
      }
      _skipWs();
      if (i < n && s.codeUnitAt(i) == 0x3A) {
        i++;
      } else {
        sink.error('json.expectedColon', i.clamp(0, n), 1,
            'diagnostics.jsonExpectedColon');
        // Recovery: if the value looks like it starts right here, keep going.
        if (i < n) {
          final c = s.codeUnitAt(i);
          if (c == 0x7D || c == 0x2C) {
            // Missing value and colon; skip to separator handling.
          }
        }
      }
      _parseValue(depth);
      if (aborted) return;
      _skipWs();
      if (i >= n) break;
      final c = s.codeUnitAt(i);
      if (c == 0x2C) {
        final commaOffset = i;
        i++;
        _skipWs();
        if (i < n && s.codeUnitAt(i) == 0x7D) {
          sink.warning('json.trailingComma', commaOffset, 1,
              'diagnostics.jsonTrailingComma',
              fix: DiagnosticFix('diagnostics.fix.removeTrailingComma', [
                DiagnosticEdit(commaOffset, 1, ''),
              ]));
          i++;
          return;
        }
        if (i >= n) {
          sink.error('json.unexpectedEnd', n, 0, 'diagnostics.jsonUnexpectedEnd');
          return;
        }
        continue;
      }
      if (c == 0x7D) {
        i++;
        return;
      }
      // Missing comma between members.
      sink.error('json.expectedComma', i, 1, 'diagnostics.jsonExpectedComma');
      if (c == 0x22) {
        // Recover by treating it as the next key.
        continue;
      }
      // Unknown token: consume one char and keep scanning inside the object.
      i++;
    }
    if (!aborted && i >= n) {
      _unclosed(openOffset, '{');
    }
  }

  void _unclosed(int openOffset, String char) {
    sink.error('json.unclosedBracket', openOffset, 1,
        'diagnostics.unclosedBracket', params: {'char': char});
  }

  void _parseArray(int depth) {
    if (depth > _maxJsonDepth) {
      _tooDeep(_maxJsonDepth);
      return;
    }
    final openOffset = i;
    i++; // [
    _skipWs();
    if (i >= n) {
      sink.error('json.unexpectedEnd', n, 0, 'diagnostics.jsonUnexpectedEnd');
      return;
    }
    if (s.codeUnitAt(i) == 0x5D) {
      i++;
      return;
    }
    while (i < n && !aborted) {
      _parseValue(depth);
      if (aborted) return;
      _skipWs();
      if (i >= n) break;
      final c = s.codeUnitAt(i);
      if (c == 0x2C) {
        final commaOffset = i;
        i++;
        _skipWs();
        if (i < n && s.codeUnitAt(i) == 0x5D) {
          sink.warning('json.trailingComma', commaOffset, 1,
              'diagnostics.jsonTrailingComma',
              fix: DiagnosticFix('diagnostics.fix.removeTrailingComma', [
                DiagnosticEdit(commaOffset, 1, ''),
              ]));
          i++;
          return;
        }
        if (i >= n) {
          sink.error('json.unexpectedEnd', n, 0, 'diagnostics.jsonUnexpectedEnd');
          return;
        }
        continue;
      }
      if (c == 0x5D) {
        i++;
        return;
      }
      sink.error('json.expectedComma', i, 1, 'diagnostics.jsonExpectedComma');
      // Recover: if the next token can start a value, parse it; otherwise
      // consume the stray character.
      if (c == 0x22 || c == 0x7B || c == 0x5B || c == 0x2D ||
          (c >= 0x30 && c <= 0x39) ||
          (c >= 0x41 && c <= 0x5A) ||
          (c >= 0x61 && c <= 0x7A)) {
        continue;
      }
      i++;
    }
    if (!aborted && i >= n) _unclosed(openOffset, '[');
  }

  String _tokenAt(int at) {
    final c = s.codeUnitAt(at);
    if (c == 0x0A || c == 0x0D) return '\\n';
    return String.fromCharCode(c);
  }

  /// Parses a double-quoted JSON string. Returns its decoded-ish raw content
  /// when [returnRaw] is true (used for duplicate-key detection).
  String? _parseString({bool returnRaw = false}) {
    final start = i;
    i++; // opening quote
    final buffer = returnRaw ? StringBuffer() : null;
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c == 0x22) {
        i++;
        return buffer?.toString();
      }
      if (c == 0x5C) {
        final escStart = i;
        i++;
        if (i >= n) {
          sink.error('json.controlCharacter', n, 0,
              'diagnostics.jsonControlCharacter');
          return buffer?.toString();
        }
        final e = s.codeUnitAt(i);
        if (e == 0x22 || e == 0x5C || e == 0x2F || e == 0x62 || e == 0x66 ||
            e == 0x6E || e == 0x72 || e == 0x74) {
          if (buffer != null) buffer.writeCharCode(e);
          i++;
          continue;
        }
        if (e == 0x75) {
          var ok = i + 4 < n;
          if (ok) {
            for (var k = 1; k <= 4; k++) {
              if (!_isHex(s.codeUnitAt(i + k))) {
                ok = false;
                break;
              }
            }
          }
          if (ok) {
            if (buffer != null) {
              buffer.write(s.substring(i + 1, i + 5));
            }
            i += 5;
            continue;
          }
          // Invalid \u escape: cover `\u` plus up to four characters (but
          // never run past the closing quote, a newline or EOF).
          var end = i + 1;
          while (end < n && end < i + 5) {
            final d = s.codeUnitAt(end);
            if (d == 0x22 || d == 0x0A || d == 0x0D) break;
            end++;
          }
          final esc = s.substring(escStart, end);
          sink.error('json.invalidEscape', escStart, end - escStart,
              'diagnostics.jsonInvalidEscape', params: {'escape': esc});
          i = end;
          continue;
        }
        final esc = s.substring(escStart, i + 1);
        sink.error('json.invalidEscape', escStart, 2, 'diagnostics.jsonInvalidEscape',
            params: {'escape': esc});
        i++;
        continue;
      }
      if (c < 0x20) {
        // Raw control character (including newline) inside a string.
        if (c == 0x0A || c == 0x0D) {
          sink.error('json.controlCharacter', i, 0,
              'diagnostics.jsonControlCharacter');
          return buffer?.toString();
        }
        sink.error('json.controlCharacter', i, 1,
            'diagnostics.jsonControlCharacter');
        i++;
        continue;
      }
      if (buffer != null) buffer.writeCharCode(c);
      i++;
    }
    // EOF inside string.
    sink.error('json.unterminatedString', start, i - start,
        'diagnostics.unterminatedString');
    return buffer?.toString();
  }

  bool _isHex(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x46) ||
      (c >= 0x61 && c <= 0x66);

  bool _isNumberPart(int c) =>
      (c >= 0x30 && c <= 0x39) ||
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      c == 0x2E ||
      c == 0x2B ||
      c == 0x2D ||
      c == 0x5F;

  static final RegExp _number = RegExp(r'-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?');

  void _parseNumber() {
    final start = i;
    final match = _number.matchAsPrefix(s, i);
    if (match == null) {
      _parseInvalidNumber();
      return;
    }
    final end = match.end;
    // A number immediately followed by identifier-ish characters is invalid
    // (`01`, `1.`, `1e`, `0x10`, `1_000`, `12px`, ...).
    if (end < n && _isNumberPart(s.codeUnitAt(end))) {
      var badEnd = end;
      while (badEnd < n && _isNumberPart(s.codeUnitAt(badEnd))) {
        badEnd++;
      }
      final token = s.substring(start, badEnd > start + 40 ? start + 40 : badEnd);
      sink.error('json.invalidNumber', start, badEnd - start,
          'diagnostics.jsonInvalidNumber', params: {'token': token});
      i = badEnd;
      return;
    }
    i = end;
  }

  void _parseInvalidNumber() {
    final start = i;
    var end = i;
    while (end < n && _isNumberPart(s.codeUnitAt(end))) {
      end++;
    }
    if (end == start) end = start + 1;
    final token = s.substring(start, end > start + 40 ? start + 40 : end);
    sink.error('json.invalidNumber', start, end - start,
        'diagnostics.jsonInvalidNumber', params: {'token': token});
    i = end;
  }

  void _parseLiteral() {
    final start = i;
    var end = i;
    while (end < n && _isNumberPart(s.codeUnitAt(end))) {
      end++;
    }
    final token = s.substring(start, end > start + 40 ? start + 40 : end);
    if (token == 'true' || token == 'false' || token == 'null') {
      i = end;
      return;
    }
    sink.error('json.invalidLiteral', start, end - start,
        'diagnostics.jsonInvalidLiteral', params: {'token': token});
    i = end;
  }
}
