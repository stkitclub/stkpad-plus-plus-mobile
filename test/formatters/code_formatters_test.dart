import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/formatters/code_formatters.dart';
import 'package:stkpad_mobile/core/syntax/language_spec.dart';

void main() {
  group('offsetToLineCol', () {
    test('maps offsets including edges to 1-based line/column', () {
      const text = 'ab\ncd\nef';
      expect(offsetToLineCol(text, 0), (1, 1));
      expect(offsetToLineCol(text, 2), (1, 3));
      expect(offsetToLineCol(text, 3), (2, 1));
      expect(offsetToLineCol(text, 6), (3, 1));
      expect(offsetToLineCol(text, 999), (3, 3));
      expect(offsetToLineCol(text, -5), (1, 1));
    });
  });

  group('JsonTools', () {
    test('validates well-formed JSON including scalars', () {
      expect(JsonTools.validate('{"a": [1, 2, true, null]}'), isNull);
      expect(JsonTools.validate('  "text"  '), isNull);
      expect(JsonTools.validate('42'), isNull);
    });

    test('reports empty and malformed JSON with line/column', () {
      final empty = JsonTools.validate('   ');
      expect(empty, isNotNull);
      expect(empty!.line, 1);
      expect(empty.column, 1);

      final bad = JsonTools.validate('{\n  "a": 1,\n  "b": }');
      expect(bad, isNotNull);
      expect(bad!.line, 3);
      expect(bad.column, greaterThan(1));
      expect(bad.offset, greaterThan(0));
    });

    test('prettyPrint respects indent size and appends newline', () {
      final result = JsonTools.prettyPrint('{"a":1,"b":[true]}', indentSize: 4);
      expect(result.isOk, isTrue);
      expect(result.output, '{\n    "a": 1,\n    "b": [\n        true\n    ]\n}\n');
    });

    test('minify removes insignificant whitespace', () {
      final result = JsonTools.minify('{\n  "a": 1,\n  "b": [1, 2]\n}');
      expect(result.isOk, isTrue);
      expect(result.output, '{"a":1,"b":[1,2]}');
    });

    test('invalid input returns an error result with no output', () {
      final pretty = JsonTools.prettyPrint('{oops}');
      expect(pretty.isOk, isFalse);
      expect(pretty.output, isNull);
      expect(pretty.issue, isNotNull);
      final mini = JsonTools.minify('');
      expect(mini.isOk, isFalse);
      expect(mini.issue!.message, contains('Empty'));
    });
  });

  group('MarkupFormatter', () {
    test('indents nested elements and preserves text', () {
      final formatted = MarkupFormatter.format('<div><p>Hello</p></div>');
      expect(formatted, '<div>\n  <p>\n    Hello\n  </p>\n</div>\n');
    });

    test('keeps raw script/style content untouched', () {
      const source = '<script>if (a < b) { x(); }</script>';
      final formatted = MarkupFormatter.format(source);
      expect(formatted, '$source\n');
    });

    test('handles comments, declarations and void HTML elements', () {
      final formatted = MarkupFormatter.format(
        '<!DOCTYPE html><!-- note --><img src="a.png"><br><p>x</p>',
      );
      expect(formatted, contains('<!DOCTYPE html>'));
      expect(formatted, contains('<!-- note -->'));
      expect(formatted, contains('<img src="a.png">'));
      expect(formatted, contains('<br>'));
      expect(formatted, contains('<p>\n  x\n</p>'));
    });

    test('trim trailing newlines to exactly one and empty stays empty', () {
      expect(MarkupFormatter.format(''), '');
      expect(MarkupFormatter.format('<a></a>\n\n\n'), '<a>\n</a>\n');
    });

    test('self-closing XML tags do not increase depth', () {
      final formatted = MarkupFormatter.format('<root><item id="1"/><item/></root>', isHtml: false);
      expect(formatted, '<root>\n  <item id="1"/>\n  <item/>\n</root>\n');
    });
  });

  group('SqlFormatter', () {
    test('uppercases keywords and breaks clauses onto new lines', () {
      expect(
        SqlFormatter.format('select a, b from t where x = 1 order by a'),
        'SELECT a, b\nFROM t\nWHERE x = 1\nORDER BY a',
      );
    });

    test('never touches keywords inside strings, identifiers or comments', () {
      const source = "select 'from where' as \"select\" from t -- where\nwhere id = 1";
      final formatted = SqlFormatter.format(source);
      expect(formatted, contains("'from where'"));
      expect(formatted, contains('"select"'));
      expect(formatted, contains('-- where'));
      expect(formatted, contains('SELECT'));
      expect(formatted, contains('\nFROM t'));
      // The comment line was already at a line start, so no blank line is inserted.
      expect(formatted, 'SELECT \'from where\' AS "select"\nFROM t -- where\nWHERE id = 1');
    });

    test('handles SQL doubled-quote escapes', () {
      const source = "select 'it''s from here' from t";
      final formatted = SqlFormatter.format(source);
      expect(formatted, "SELECT 'it''s from here'\nFROM t");
    });

    test('supports JOIN, UNION, INSERT, UPDATE and DELETE clause breaks', () {
      final join = SqlFormatter.format('select * from a join b on a.id = b.id');
      expect(join, 'SELECT *\nFROM a\nJOIN b\nON a.id = b.id');
      final union = SqlFormatter.format('select 1 union select 2');
      expect(union, 'SELECT 1\nUNION SELECT 2');
      expect(SqlFormatter.format('insert into t values (1)'), 'INSERT INTO t\nVALUES (1)');
      expect(SqlFormatter.format('update t set a = 1'), 'UPDATE t\nSET a = 1');
      expect(SqlFormatter.format('delete from t'), 'DELETE\nFROM t');
    });

    test('unterminated quote or comment never crashes', () {
      expect(SqlFormatter.format("select 'abc"), "SELECT 'abc");
      expect(SqlFormatter.format('select 1 /* open'), 'SELECT 1 /* open');
      expect(SqlFormatter.format('select 1 -- tail'), 'SELECT 1 -- tail');
    });
  });

  group('BracketDiagnostics', () {
    test('balanced code returns null', () {
      expect(BracketDiagnostics.check('function f(a) { return [a, {x: 1}]; }',
          CodeLanguage.javascript), isNull);
      expect(BracketDiagnostics.check('', CodeLanguage.javascript), isNull);
    });

    test('plain text and markdown are skipped', () {
      expect(BracketDiagnostics.check('(((', CodeLanguage.plainText), isNull);
      expect(BracketDiagnostics.check('(((', CodeLanguage.markdown), isNull);
    });

    test('detects unexpected and unclosed brackets with location', () {
      final extra = BracketDiagnostics.check('a = 1)\nb = 2', CodeLanguage.python)!;
      expect(extra.line, 1);
      expect(extra.column, 6);
      expect(extra.message, contains('Unexpected'));

      final missing = BracketDiagnostics.check('function f() {\n  return (1;\n}',
          CodeLanguage.javascript)!;
      expect(missing.message, contains("Expected ')'"));
      expect(missing.line, 3);

      final unclosed = BracketDiagnostics.check('if (a) {', CodeLanguage.c)!;
      expect(unclosed.message, contains('Unclosed'));
      expect(unclosed.offset, 7);
    });

    test('ignores brackets in strings and comments for each language', () {
      expect(BracketDiagnostics.check('"(" // (\n/* ) */', CodeLanguage.javascript),
          isNull);
      // C preprocessor #include and CSS hex colors are not comments.
      expect(BracketDiagnostics.check('#include <stdio.h>\nint main() { return 0; }',
          CodeLanguage.c), isNull);
      expect(BracketDiagnostics.check('a { color: #fff; }', CodeLanguage.css), isNull);
      expect(BracketDiagnostics.check('a { /* ) */ color: red; }', CodeLanguage.css),
          isNull);
    });

    test('handles SQL doubled quotes, Python triple quotes and HTML comments', () {
      expect(BracketDiagnostics.check("SELECT 'it''s (ok)';", CodeLanguage.sql), isNull);
      expect(BracketDiagnostics.check("SELECT 'a''b' FROM t WHERE x IN (1, 2)",
          CodeLanguage.sql), isNull);
      expect(BracketDiagnostics.check('x = """ ( [ { """', CodeLanguage.python), isNull);
      expect(BracketDiagnostics.check("s = ''' )) '''", CodeLanguage.python), isNull);
      expect(BracketDiagnostics.check('<!-- ( --><div>{x}</div>', CodeLanguage.html),
          isNull);
    });

    test('HTML/XML tags do not confuse bracket balance', () {
      expect(BracketDiagnostics.check('<root><item>{}</item></root>', CodeLanguage.xml),
          isNull);
    });
  });
}
