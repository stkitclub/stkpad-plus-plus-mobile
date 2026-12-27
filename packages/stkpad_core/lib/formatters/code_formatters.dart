import 'dart:convert';
import '../syntax/language_spec.dart';

class ValidationIssue {
  const ValidationIssue({
    required this.line,
    required this.column,
    required this.offset,
    required this.message,
  });

  final int line; // 1-based
  final int column; // 1-based
  final int offset;
  final String message;
}

class FormatResult {
  const FormatResult.ok(this.output) : issue = null;
  const FormatResult.error(this.issue) : output = null;

  final String? output;
  final ValidationIssue? issue;
  bool get isOk => issue == null && output != null;
}

/// Converts a character offset to 1-based (line, column).
(int line, int column) offsetToLineCol(String text, int offset) {
  final clamped = offset.clamp(0, text.length);
  var line = 1;
  var col = 1;
  for (var i = 0; i < clamped; i++) {
    if (text.codeUnitAt(i) == 10) {
      line++;
      col = 1;
    } else {
      col++;
    }
  }
  return (line, col);
}

/// Strict JSON validator, pretty-printer, and minifier powered by dart:convert.
class JsonTools {
  JsonTools._();

  static ValidationIssue? validate(String source) {
    final trimmed = source.trim();
    if (trimmed.isEmpty) {
      return const ValidationIssue(
        line: 1,
        column: 1,
        offset: 0,
        message: 'Empty JSON input',
      );
    }
    try {
      json.decode(source);
      return null;
    } on FormatException catch (e) {
      final offset = (e.offset ?? 0).clamp(0, source.length);
      final (line, col) = offsetToLineCol(source, offset);
      return ValidationIssue(
        line: line,
        column: col,
        offset: offset,
        message: e.message,
      );
    }
  }

  static FormatResult prettyPrint(String source, {int indentSize = 2}) {
    final issue = validate(source);
    if (issue != null) return FormatResult.error(issue);
    final decoded = json.decode(source);
    final encoder = JsonEncoder.withIndent(' ' * indentSize);
    return FormatResult.ok('${encoder.convert(decoded)}\n');
  }

  static FormatResult minify(String source) {
    final issue = validate(source);
    if (issue != null) return FormatResult.error(issue);
    final decoded = json.decode(source);
    return FormatResult.ok(json.encode(decoded));
  }
}

/// State-machine HTML / XML formatter that preserves <script>, <style>, <pre>,
/// comments, CDATA, declarations, and HTML void elements cleanly.
class MarkupFormatter {
  MarkupFormatter._();

  static const Set<String> _voidHtmlTags = {
    'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input',
    'link', 'meta', 'param', 'source', 'track', 'wbr',
  };

  static const Set<String> _rawContentTags = {'script', 'style', 'pre', 'textarea'};

  static String format(String source, {int indentSize = 2, bool isHtml = true}) {
    final indentUnit = ' ' * indentSize;
    final out = StringBuffer();
    var depth = 0;
    var i = 0;
    final len = source.length;
    var needNewline = false;

    void writeIndent() {
      for (var k = 0; k < depth; k++) {
        out.write(indentUnit);
      }
    }

    while (i < len) {
      if (source[i] == '<') {
        // 1. HTML/XML comment
        if (source.startsWith('<!--', i)) {
          final end = source.indexOf('-->', i + 4);
          final token = end == -1 ? source.substring(i) : source.substring(i, end + 3);
          if (out.isNotEmpty) out.writeln();
          writeIndent();
          out.write(token.trim());
          needNewline = true;
          i = end == -1 ? len : end + 3;
          continue;
        }
        // 2. CDATA
        if (source.startsWith('<![CDATA[', i)) {
          final end = source.indexOf(']]>', i + 9);
          final token = end == -1 ? source.substring(i) : source.substring(i, end + 3);
          if (out.isNotEmpty) out.writeln();
          writeIndent();
          out.write(token);
          needNewline = true;
          i = end == -1 ? len : end + 3;
          continue;
        }
        // 3. Processing instruction <?xml ...?> or <!DOCTYPE ...>
        if (source.startsWith('<?', i) || source.startsWith('<!', i)) {
          final end = source.indexOf('>', i + 2);
          final token = end == -1 ? source.substring(i) : source.substring(i, end + 1);
          if (out.isNotEmpty) out.writeln();
          writeIndent();
          out.write(token.trim());
          needNewline = true;
          i = end == -1 ? len : end + 1;
          continue;
        }

        // 4. Normal opening/closing/self-closing tag (quote-aware scan for '>')
        var j = i + 1;
        String? quote;
        while (j < len) {
          final ch = source[j];
          if (quote != null) {
            if (ch == quote) quote = null;
          } else {
            if (ch == '"' || ch == "'") {
              quote = ch;
            } else if (ch == '>') {
              break;
            }
          }
          j++;
        }
        if (j >= len) {
          out.write(source.substring(i));
          break;
        }
        final tag = source.substring(i, j + 1);
        final isClosing = tag.startsWith('</');
        final isSelfClosing = tag.endsWith('/>');
        final nameMatch = RegExp(r'^</?([A-Za-z][A-Za-z0-9:\-_]*)').firstMatch(tag);
        final tagName = (nameMatch?.group(1) ?? '').toLowerCase();
        final isVoid = isHtml && _voidHtmlTags.contains(tagName);

        if (isClosing && depth > 0) depth--;

        if (out.isNotEmpty) out.writeln();
        writeIndent();
        out.write(tag);
        needNewline = true;

        // Preserve raw content tags verbatim (script, style, pre, textarea)
        if (!isClosing && !isSelfClosing && isHtml && _rawContentTags.contains(tagName)) {
          final closePattern = RegExp('</\\s*$tagName\\s*>', caseSensitive: false);
          final match = closePattern.firstMatch(source.substring(j + 1));
          if (match != null) {
            final innerEnd = j + 1 + match.start;
            final closeEnd = j + 1 + match.end;
            final inner = source.substring(j + 1, innerEnd);
            if (inner.trim().isNotEmpty) {
              out.write(inner);
            }
            out.write(source.substring(innerEnd, closeEnd));
            i = closeEnd;
            continue;
          }
        }

        if (!isClosing && !isSelfClosing && !isVoid) {
          depth++;
        }
        i = j + 1;
      } else {
        final nextTag = source.indexOf('<', i);
        final rawText = nextTag == -1 ? source.substring(i) : source.substring(i, nextTag);
        final collapsed = rawText.trim();
        if (collapsed.isNotEmpty) {
          if (needNewline && out.isNotEmpty) out.writeln();
          writeIndent();
          out.write(collapsed);
          needNewline = true;
        }
        i = nextTag == -1 ? len : nextTag;
      }
    }

    final result = out.toString().trimRight();
    if (result.isEmpty) return '';
    return '$result\n';
  }
}

/// Safe SQL keyword formatter that skips string literals, quoted identifiers, and comments.
class SqlFormatter {
  SqlFormatter._();

  static const Set<String> _majorKeywords = {
    'SELECT', 'FROM', 'WHERE', 'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET',
    'DELETE', 'CREATE', 'TABLE', 'DROP', 'ALTER', 'ADD', 'INDEX', 'PRIMARY',
    'KEY', 'FOREIGN', 'REFERENCES', 'JOIN', 'INNER', 'LEFT', 'RIGHT', 'FULL',
    'OUTER', 'ON', 'AS', 'AND', 'OR', 'NOT', 'NULL', 'IS', 'IN', 'LIKE',
    'BETWEEN', 'ORDER', 'BY', 'ASC', 'DESC', 'GROUP', 'HAVING', 'LIMIT',
    'OFFSET', 'DISTINCT', 'UNION', 'ALL', 'CASE', 'WHEN', 'THEN', 'ELSE',
    'END', 'COUNT', 'SUM', 'AVG', 'MIN', 'MAX', 'BEGIN', 'COMMIT', 'ROLLBACK',
    'IF', 'EXISTS', 'INTEGER', 'INT', 'VARCHAR', 'TEXT', 'BOOLEAN', 'DATE',
    'TIMESTAMP', 'FLOAT', 'DEFAULT',
  };

  static final RegExp _clauseBreak = RegExp(
    r'^(FROM|WHERE|ORDER|GROUP|HAVING|LIMIT|INNER|LEFT|RIGHT|FULL|JOIN|ON|UNION|VALUES|SET|INSERT|UPDATE|DELETE)$',
  );

  static String format(String source) {
    final out = StringBuffer();
    final len = source.length;
    var i = 0;

    while (i < len) {
      final ch = source[i];
      // Single-line comment --
      if (ch == '-' && i + 1 < len && source[i + 1] == '-') {
        final end = source.indexOf('\n', i);
        if (end == -1) {
          out.write(source.substring(i));
          break;
        }
        out.write(source.substring(i, end + 1));
        i = end + 1;
        continue;
      }
      // Block comment /* ... */
      if (ch == '/' && i + 1 < len && source[i + 1] == '*') {
        final end = source.indexOf('*/', i + 2);
        if (end == -1) {
          out.write(source.substring(i));
          break;
        }
        out.write(source.substring(i, end + 2));
        i = end + 2;
        continue;
      }
      // Single-quoted string literal '...' (handles escaped '')
      if (ch == "'") {
        var j = i + 1;
        while (j < len) {
          if (source[j] == "'") {
            if (j + 1 < len && source[j + 1] == "'") {
              j += 2;
              continue;
            }
            j++;
            break;
          }
          j++;
        }
        out.write(source.substring(i, j));
        i = j;
        continue;
      }
      // Double-quoted identifier "..." (handles escaped "")
      if (ch == '"') {
        var j = i + 1;
        while (j < len) {
          if (source[j] == '"') {
            if (j + 1 < len && source[j + 1] == '"') {
              j += 2;
              continue;
            }
            j++;
            break;
          }
          j++;
        }
        out.write(source.substring(i, j));
        i = j;
        continue;
      }
      // Horizontal whitespace before a clause keyword becomes the clause
      // newline instead of leaving trailing spaces on the previous line.
      if (ch == ' ' || ch == '\t') {
        var j = i;
        while (j < len && (source[j] == ' ' || source[j] == '\t')) {
          j++;
        }
        if (j < len && _isIdentStart(source[j])) {
          var k = j + 1;
          while (k < len && _isIdentPart(source[k])) {
            k++;
          }
          final nextWord = source.substring(j, k).toUpperCase();
          if (_clauseBreak.hasMatch(nextWord)) {
            final tail = out.toString();
            final lastNl = tail.lastIndexOf('\n');
            final currentLine = lastNl == -1 ? tail : tail.substring(lastNl + 1);
            if (currentLine.trim().isNotEmpty) {
              out.write('\n');
              i = j;
              continue;
            }
          }
        }
        out.write(ch);
        i++;
        continue;
      }
      // Identifier / SQL keyword
      if (_isIdentStart(ch)) {
        var j = i + 1;
        while (j < len && _isIdentPart(source[j])) {
          j++;
        }
        final word = source.substring(i, j);
        final upper = word.toUpperCase();
        if (_majorKeywords.contains(upper)) {
          if (_clauseBreak.hasMatch(upper) &&
              out.isNotEmpty &&
              !out.toString().endsWith('\n')) {
            // Avoid double newline when already preceded by whitespace at line start
            final tail = out.toString();
            final lastNl = tail.lastIndexOf('\n');
            final currentLine = lastNl == -1 ? tail : tail.substring(lastNl + 1);
            if (currentLine.trim().isNotEmpty) {
              out.write('\n');
            }
          }
          out.write(upper);
        } else {
          out.write(word);
        }
        i = j;
        continue;
      }

      out.write(ch);
      i++;
    }
    return out.toString();
  }

  static bool _isIdentStart(String c) {
    final code = c.codeUnitAt(0);
    return (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code == 95;
  }

  static bool _isIdentPart(String c) {
    final code = c.codeUnitAt(0);
    return _isIdentStart(c) || (code >= 48 && code <= 57);
  }
}

/// Comment- and string-aware bracket balance checker (zero false positives on prose/strings).
class BracketDiagnostics {
  BracketDiagnostics._();

  static const Set<CodeLanguage> _skipLanguages = {
    CodeLanguage.plainText,
    CodeLanguage.markdown,
  };

  static const Map<String, String> _openToClose = {
    '(': ')',
    '[': ']',
    '{': '}',
  };

  static const Map<String, String> _closeToOpen = {
    ')': '(',
    ']': '[',
    '}': '{',
  };

  /// Returns true when the `/` at [index] starts a JS/TS regular expression
  /// literal rather than a division operator.
  static bool _startsJsRegex(String source, int index) {
    var i = index - 1;
    while (i >= 0) {
      final c = source[i];
      if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
        i--;
        continue;
      }
      break;
    }
    if (i < 0) return true;
    final prev = source[i];
    // After a closing paren/bracket/brace, quote or identifier/digit, a slash
    // is a division operator. Keywords that expect an expression are checked
    // below for identifier endings.
    if (prev == ')' || prev == ']' || prev == '}' || prev == '"' || prev == "'"
        || prev == '`') {
      return false;
    }
    final isIdent = RegExp(r'[A-Za-z0-9_$]').hasMatch(prev);
    if (!isIdent) return true;
    var w = i;
    while (w >= 0 && RegExp(r'[A-Za-z0-9_$]').hasMatch(source[w])) {
      w--;
    }
    final word = source.substring(w + 1, i + 1);
    const expressionKeywords = {
      'return',
      'case',
      'typeof',
      'instanceof',
      'in',
      'of',
      'delete',
      'void',
      'throw',
      'new',
      'yield',
      'await',
      'else',
      'do',
    };
    return expressionKeywords.contains(word);
  }

  static bool _usesJsRegex(CodeLanguage language) =>
      language == CodeLanguage.javascript ||
      language == CodeLanguage.typescript;

  /// Checks Python block indentation: unexpected indents, missing indented
  /// blocks after a `:` header, and dedents that match no outer level.
  static ValidationIssue? _checkPythonIndentation(String source) {
    final lines = source.split('\n');
    final indentStack = <int>[0];
    var expectIndent = false;
    var bracketDepth = 0;
    String? triple;
    var backslashCont = false;
    var lineStartOffset = 0;

    for (var li = 0; li < lines.length; li++) {
      final raw = lines[li];
      final lineOffset = lineStartOffset;
      lineStartOffset += raw.length + 1;

      final isLogicalStart =
          bracketDepth == 0 && triple == null && !backslashCont;
      final code = StringBuffer();
      var i = 0;
      var endedInBackslash = false;

      while (i < raw.length) {
        if (triple != null) {
          final close = raw.indexOf(triple, i);
          if (close == -1) {
            i = raw.length;
          } else {
            i = close + triple.length;
            triple = null;
          }
          continue;
        }
        final ch = raw[i];
        if (ch == '#') break;
        if (raw.startsWith("'''", i) || raw.startsWith('"""', i)) {
          final q = raw.substring(i, i + 3);
          final close = raw.indexOf(q, i + 3);
          if (close == -1) {
            triple = q;
            i = raw.length;
          } else {
            i = close + 3;
          }
          continue;
        }
        if (ch == '"' || ch == "'") {
          final q = ch;
          i++;
          while (i < raw.length) {
            if (raw[i] == '\\') {
              i += 2;
              continue;
            }
            if (raw[i] == q) {
              i++;
              break;
            }
            i++;
          }
          continue;
        }
        if (ch == '(' || ch == '[' || ch == '{') {
          bracketDepth++;
        } else if (ch == ')' || ch == ']' || ch == '}') {
          if (bracketDepth > 0) bracketDepth--;
        } else {
          code.write(ch);
          if (ch != ' ' && ch != '\t' && ch != '\r') {
            endedInBackslash = ch == '\\';
          }
        }
        i++;
      }

      backslashCont = endedInBackslash && bracketDepth == 0 && triple == null;
      if (!isLogicalStart) continue;

      final trimmed = code.toString().trim();
      if (trimmed.isEmpty) continue;

      var indent = 0;
      for (var k = 0; k < raw.length; k++) {
        final c = raw[k];
        if (c == ' ') {
          indent++;
        } else if (c == '\t') {
          indent = (indent ~/ 8 + 1) * 8;
        } else {
          break;
        }
      }

      if (expectIndent) {
        if (indent <= indentStack.last) {
          final (line, col) = offsetToLineCol(source, lineOffset);
          return ValidationIssue(
            line: line,
            column: col,
            offset: lineOffset,
            message: 'Expected an indented block',
          );
        }
        indentStack.add(indent);
      } else if (indent > indentStack.last) {
        final (line, col) = offsetToLineCol(source, lineOffset + indent);
        return ValidationIssue(
          line: line,
          column: col,
          offset: lineOffset + indent,
          message: 'Unexpected indent',
        );
      } else if (indent < indentStack.last) {
        while (indentStack.length > 1 && indent < indentStack.last) {
          indentStack.removeLast();
        }
        if (indent != indentStack.last) {
          final (line, col) = offsetToLineCol(source, lineOffset + indent);
          return ValidationIssue(
            line: line,
            column: col,
            offset: lineOffset + indent,
            message: 'Unindent does not match any outer indentation level',
          );
        }
      }
      expectIndent = trimmed.endsWith(':');
    }
    return null;
  }

  static ValidationIssue? check(String source, CodeLanguage language) {
    if (_skipLanguages.contains(language) || source.isEmpty) return null;
    final issue = _checkBrackets(source, language);
    if (issue != null) return issue;
    if (language == CodeLanguage.python) {
      return _checkPythonIndentation(source);
    }
    return null;
  }

  static ValidationIssue? _checkBrackets(String source, CodeLanguage language) {
    final stack = <({String ch, int offset})>[];
    final len = source.length;
    var i = 0;

    final usesSlashComment = {
      CodeLanguage.javascript,
      CodeLanguage.typescript,
      CodeLanguage.css,
      CodeLanguage.c,
      CodeLanguage.cpp,
      CodeLanguage.java,
      CodeLanguage.csharp,
      CodeLanguage.php,
    }.contains(language);

    final usesHashComment = {
      CodeLanguage.python,
      CodeLanguage.yaml,
      CodeLanguage.bash,
      CodeLanguage.php,
    }.contains(language);

    final usesDashComment = language == CodeLanguage.sql;
    final usesHtmlComment =
        language == CodeLanguage.html || language == CodeLanguage.xml;
    var inMarkupTag = false;

    while (i < len) {
      final ch = source[i];

      // Block comments
      if (usesSlashComment && ch == '/' && i + 1 < len && source[i + 1] == '*') {
        final end = source.indexOf('*/', i + 2);
        if (end == -1) {
          final (line, col) = offsetToLineCol(source, i);
          return ValidationIssue(
            line: line,
            column: col,
            offset: i,
            message: 'Unterminated block comment',
          );
        }
        i = end + 2;
        continue;
      }
      if (usesHtmlComment && source.startsWith('<!--', i)) {
        final end = source.indexOf('-->', i + 4);
        if (end == -1) {
          final (line, col) = offsetToLineCol(source, i);
          return ValidationIssue(
            line: line,
            column: col,
            offset: i,
            message: 'Unterminated comment',
          );
        }
        i = end + 3;
        continue;
      }

      // Line comments
      if (usesSlashComment && ch == '/' && i + 1 < len && source[i + 1] == '/') {
        final end = source.indexOf('\n', i);
        if (end == -1) break;
        i = end + 1;
        continue;
      }
      if (usesHashComment && ch == '#') {
        final end = source.indexOf('\n', i);
        if (end == -1) break;
        i = end + 1;
        continue;
      }
      if (usesDashComment && ch == '-' && i + 1 < len && source[i + 1] == '-') {
        final end = source.indexOf('\n', i);
        if (end == -1) break;
        i = end + 1;
        continue;
      }

      // JS/TS regex literals (`/\(foo\)/`): brackets inside are pattern text,
      // not code. Only treat `/` as a regex start where an expression can
      // begin (not after an identifier, number, `)`, `]` or `}`).
      if (_usesJsRegex(language) &&
          ch == '/' &&
          _startsJsRegex(source, i)) {
        var j = i + 1;
        var inClass = false;
        var closed = false;
        while (j < len) {
          final c = source[j];
          if (c == '\\') {
            j += 2;
            continue;
          }
          if (c == '\n') break;
          if (c == '[') {
            inClass = true;
          } else if (c == ']') {
            inClass = false;
          } else if (c == '/' && !inClass) {
            j++;
            while (j < len && RegExp(r'[a-z]').hasMatch(source[j])) {
              j++;
            }
            closed = true;
            break;
          }
          j++;
        }
        if (closed) {
          i = j;
          continue;
        }
      }

      // Triple-quoted Python strings ('''...''' / """...""")
      if (language == CodeLanguage.python &&
          (source.startsWith("'''", i) || source.startsWith('"""', i))) {
        final q = source.substring(i, i + 3);
        final end = source.indexOf(q, i + 3);
        if (end == -1) {
          final (line, col) = offsetToLineCol(source, i);
          return ValidationIssue(
            line: line,
            column: col,
            offset: i,
            message: 'Unterminated string',
          );
        }
        i = end + 3;
        continue;
      }

      // Inside HTML/XML, quotes only start strings within a tag; bare
      // apostrophes in text ("It's") are prose, not unterminated strings.
      if (usesHtmlComment) {
        if (ch == '<') {
          inMarkupTag = true;
        } else if (ch == '>' && inMarkupTag) {
          inMarkupTag = false;
        }
      }

      // Strings ('...', "...", `...`)
      if ((ch == '"' || ch == "'" || ch == '`') &&
          (!usesHtmlComment || inMarkupTag)) {
        final quote = ch;
        final start = i;
        final sqlQuote = language == CodeLanguage.sql && quote != '`';
        var closed = false;
        i++;
        while (i < len) {
          if (source[i] == '\\' && !sqlQuote) {
            i += 2;
            continue;
          }
          if (source[i] == quote) {
            // SQL escapes quotes by doubling them ('It''s').
            if (sqlQuote && i + 1 < len && source[i + 1] == quote) {
              i += 2;
              continue;
            }
            i++;
            closed = true;
            break;
          }
          i++;
        }
        // Markup text may contain bare apostrophes ("It's"), so an unmatched
        // quote is only an error in real programming/data languages.
        if (!closed &&
            language != CodeLanguage.html &&
            language != CodeLanguage.xml &&
            language != CodeLanguage.markdown) {
          final (line, col) = offsetToLineCol(source, start);
          return ValidationIssue(
            line: line,
            column: col,
            offset: start,
            message: 'Unterminated string',
          );
        }
        continue;
      }

      if (_openToClose.containsKey(ch)) {
        stack.add((ch: ch, offset: i));
      } else if (_closeToOpen.containsKey(ch)) {
        if (stack.isEmpty) {
          final (line, col) = offsetToLineCol(source, i);
          return ValidationIssue(
            line: line,
            column: col,
            offset: i,
            message: "Unexpected '$ch'",
          );
        }
        final top = stack.last;
        if (_openToClose[top.ch] != ch) {
          final (line, col) = offsetToLineCol(source, i);
          return ValidationIssue(
            line: line,
            column: col,
            offset: i,
            message: "Expected '${_openToClose[top.ch]}' but found '$ch'",
          );
        }
        stack.removeLast();
      }
      i++;
    }

    if (stack.isNotEmpty) {
      final unclosed = stack.last;
      final (line, col) = offsetToLineCol(source, unclosed.offset);
      return ValidationIssue(
        line: line,
        column: col,
        offset: unclosed.offset,
        message: "Unclosed '${unclosed.ch}'",
      );
    }
    return null;
  }
}

/// Chooses the right formatter for a document when "Format on save" is on.
///
/// Returns the formatted text only when it is valid and actually changes the
/// document; otherwise returns `null` so saving never fails or corrupts a file
/// because of a formatting problem.
class SaveFormatter {
  SaveFormatter._();

  static String? format(
    String content,
    CodeLanguage language, {
    int indentSize = 2,
  }) {
    final String formatted;
    switch (language) {
      case CodeLanguage.json:
        final result = JsonTools.prettyPrint(content, indentSize: indentSize);
        if (!result.isOk) return null;
        formatted = result.output!;
      case CodeLanguage.html:
        formatted = MarkupFormatter.format(
          content,
          indentSize: indentSize,
          isHtml: true,
        );
      case CodeLanguage.xml:
        formatted = MarkupFormatter.format(
          content,
          indentSize: indentSize,
          isHtml: false,
        );
      case CodeLanguage.sql:
        formatted = SqlFormatter.format(content);
      default:
        return null;
    }
    return formatted == content ? null : formatted;
  }
}
