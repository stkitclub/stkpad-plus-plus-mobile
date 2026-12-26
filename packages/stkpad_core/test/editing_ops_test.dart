import 'dart:math';

import 'package:stkpad_core/stkpad_core.dart';
import 'package:test/test.dart';

int lineOf(String text, int offset) {
  var line = 0;
  for (var i = 0; i < offset; i++) {
    if (text.codeUnitAt(i) == 10) line++;
  }
  return line;
}

void main() {
  group('EditingOps line operations', () {
    test('duplicateLines inserts a copy right below and selects it', () {
      const text = 'a\nb\nc';
      final r = EditingOps.duplicateLines(text, 2, 2); // caret on b
      expect(r.changed, isTrue);
      expect(r.text, 'a\nb\nb\nc');
      expect(r.text.substring(r.selectionStart, r.selectionEnd), 'b\n');
    });

    test('duplicateLines duplicates a multi-line selection', () {
      const text = 'one\ntwo\nthree\nfour';
      final r = EditingOps.duplicateLines(text, 0, text.indexOf('three'));
      expect(r.text, 'one\ntwo\none\ntwo\nthree\nfour');
      expect(r.selectionStart, 8);
      expect(r.text.substring(r.selectionStart, r.selectionEnd), 'one\ntwo\n');
    });

    test('duplicateLines on an empty document is a no-op', () {
      final r = EditingOps.duplicateLines('', 0, 0);
      expect(r.changed, isFalse);
      expect(r.text, '');
    });

    test('duplicateLines keeps a trailing newline and ignores the empty '
        'selection end line', () {
      const text = 'a\nb\n';
      final r = EditingOps.duplicateLines(text, 0, 3); // lines a and b
      expect(r.text, 'a\nb\na\nb\n');
      expect(r.selectionStart, 4);
      expect(r.selectionEnd, 8);
      expect(r.text.substring(r.selectionStart, r.selectionEnd), 'a\nb\n');
      // Selecting through EOF duplicates only the logical lines.
      final all = EditingOps.duplicateLines(text, 0, text.length);
      expect(all.text, 'a\nb\na\nb\n');
      expect(all.selectionEnd, 8);
    });

    test('moveLinesUp swaps with the previous line and keeps selection', () {
      const text = 'a\nb\nc';
      final r = EditingOps.moveLinesUp(text, 2, 3);
      expect(r.changed, isTrue);
      expect(r.text, 'b\na\nc');
      expect(r.text.substring(r.selectionStart, r.selectionEnd), 'b\n');
    });

    test('moveLinesUp at the first line is unchanged', () {
      final r = EditingOps.moveLinesUp('a\nb', 0, 1);
      expect(r.changed, isFalse);
      expect(r.text, 'a\nb');
    });

    test('moveLinesDown swaps with the next line and keeps selection', () {
      const text = 'a\nb\nc';
      final r = EditingOps.moveLinesDown(text, 0, 1);
      expect(r.changed, isTrue);
      expect(r.text, 'b\na\nc');
      expect(r.text.substring(r.selectionStart, r.selectionEnd), 'a\n');
    });

    test('moveLinesDown of a multi-line block moves the whole block', () {
      const text = 'a\nb\nc\nd';
      final r = EditingOps.moveLinesDown(text, 0, 3); // a and b
      expect(r.text, 'c\na\nb\nd');
      expect(r.text.substring(r.selectionStart, r.selectionEnd), 'a\nb\n');
    });

    test('moveLinesDown at the last line (with and without trailing newline) '
        'is unchanged', () {
      expect(EditingOps.moveLinesDown('a\nb', 2, 3).changed, isFalse);
      expect(EditingOps.moveLinesDown('a\nb', 0, 1).text, 'b\na');
      expect(EditingOps.moveLinesDown('a\nb\n', 0, 1).text, 'b\na\n');
      // Selecting through EOF includes the trailing empty line at the bottom.
      expect(EditingOps.moveLinesDown('a\nb\n', 0, 4).changed, isFalse);
      expect(EditingOps.moveLinesDown('a\nb\n\nc', 2, 4).text, 'a\n\nb\nc');
      // Moving a middle line down swaps it with the following real line.
      expect(EditingOps.moveLinesDown('a\nb\nc', 0, 1).text, 'b\na\nc');
    });

    test('deleteLines removes selected lines and places the caret', () {
      const text = 'a\nb\nc';
      final r = EditingOps.deleteLines(text, 2, 3); // delete b
      expect(r.text, 'a\nc');
      expect(r.selectionStart, 2);
    });

    test('deleteLines at the end does not leave a stray newline', () {
      final r = EditingOps.deleteLines('a\nb\nc', 4, 5); // delete c
      expect(r.text, 'a\nb');
      expect(r.selectionStart, 3);
    });

    test('deleteLines at the start removes the leading line', () {
      final r = EditingOps.deleteLines('a\nb\nc', 0, 4);
      expect(r.text, 'c');
      expect(r.selectionStart, 0);
    });

    test('deleteLines of the whole document yields an empty document', () {
      final r = EditingOps.deleteLines('only line', 0, 9);
      expect(r.text, '');
      expect(r.selectionStart, 0);
    });

    test('deleteLines with a trailing newline is stable', () {
      final r = EditingOps.deleteLines('a\nb\n', 2, 3);
      expect(r.text, 'a\n');
    });
  });

  group('EditingOps outline', () {
    test('JSON lists keys with nesting depth', () {
      const json = '{\n  "name": "stkpad",\n  "nested": {\n    "inner": [\n      1,\n      2\n    ]\n  }\n}';
      final entries = EditingOps.outline(CodeLanguage.json, json);
      expect(entries.map((e) => e.name), ['name', 'nested', 'inner']);
      expect(entries.map((e) => e.line), [2, 3, 4]);
      expect(entries[2].depth, 2);
      expect(entries.every((e) => e.kind == 'key'), isTrue);
    });

    test('YAML lists keys and ignores comments', () {
      const yaml = '# comment\nexpected: 3\nmodel:\n  name: demo\n  layers:\n    - dense\n';
      final entries = EditingOps.outline(CodeLanguage.yaml, yaml);
      expect(entries.map((e) => e.name), ['expected', 'model', 'name', 'layers']);
      expect(entries.map((e) => e.depth), [0, 0, 1, 1]);
    });

    test('Markdown lists headings by level', () {
      const md = '# Title\ntext\n## Section\n### Sub\n';
      final entries = EditingOps.outline(CodeLanguage.markdown, md);
      expect(entries.map((e) => e.name), ['Title', 'Section', 'Sub']);
      expect(entries.map((e) => e.depth), [0, 1, 2]);
    });

    test('Python lists classes, functions and methods', () {
      const py = 'class App:\n    def run(self):\n        pass\n\ndef main():\n    pass\n';
      final entries = EditingOps.outline(CodeLanguage.python, py);
      expect(entries.map((e) => e.name), ['App', 'run', 'main']);
      expect(entries.map((e) => e.kind), ['class', 'method', 'function']);
      expect(entries[1].depth, 1);
      expect(entries[2].depth, 0);
    });

    test('JavaScript/TypeScript lists classes, functions and methods', () {
      const js = '''
class Store {
  load() {
    return 1;
  }
}
function boot() {
}
const arrow = () => {
};
interface Shape {
}
''';
      final entries = EditingOps.outline(CodeLanguage.typescript, js);
      expect(entries.map((e) => e.name),
          containsAll(['Store', 'boot', 'arrow', 'Shape']));
      expect(entries.any((e) => e.kind == 'method' && e.name == 'load'), isTrue);
      expect(entries.any((e) => e.kind == 'class' && e.name == 'Store'), isTrue);
    });

    test('HTML/XML lists structural tags and ids', () {
      const html = '<!DOCTYPE html>\n<html>\n<body>\n<div>\n<p>hi</p>\n</div>\n</body>\n</html>';
      final entries = EditingOps.outline(CodeLanguage.html, html);
      expect(entries.map((e) => e.name), ['html', 'body', 'div', 'p']);
      expect(entries.map((e) => e.depth), [0, 1, 2, 3]);

      const xml = '<root>\n  <item id="first">\n    <child/>\n  </item>\n</root>';
      final xmlEntries = EditingOps.outline(CodeLanguage.xml, xml);
      expect(xmlEntries.map((e) => e.name), ['root', 'item#first', 'child']);
    });

    test('CSS lists top-level selectors only', () {
      const css = '.a {\n  color: red;\n}\n#b .c, .d {\n  margin: 0;\n}\n';
      final entries = EditingOps.outline(CodeLanguage.css, css);
      expect(entries.map((e) => e.name), ['.a', '#b .c, .d']);
      expect(entries.map((e) => e.line), [1, 4]);
    });

    test('C-family lists types and functions', () {
      const java = 'public class Main {\n  public static void main(String[] args) {\n    if (x) {\n    }\n  }\n}';
      final entries = EditingOps.outline(CodeLanguage.java, java);
      expect(entries.map((e) => e.name), ['Main', 'main']);
      expect(entries.map((e) => e.kind), ['type', 'function']);
    });

    test('SQL lists CREATE objects', () {
      const sql = 'CREATE TABLE users (id INT);\ncreate or replace view active_users as select * from users;\n';
      final entries = EditingOps.outline(CodeLanguage.sql, sql);
      expect(entries.map((e) => e.name), ['users', 'active_users']);
      expect(entries.map((e) => e.kind), ['table', 'view']);
    });

    test('empty and plain-text documents yield no outline', () {
      expect(EditingOps.outline(CodeLanguage.json, '   '), isEmpty);
      expect(EditingOps.outline(CodeLanguage.plainText, 'hello'), isEmpty);
    });

    test('outline never throws on arbitrary input in any language', () {
      final rnd = Random(7);
      const alphabet = 'abc{}()[]<>/\\"\'`#:- \n\t\$*_=;,.';
      for (final lang in CodeLanguage.values) {
        for (var i = 0; i < 20; i++) {
          final len = rnd.nextInt(200);
          final text = String.fromCharCodes(List.generate(
              len, (_) => alphabet.codeUnitAt(rnd.nextInt(alphabet.length))));
          expect(() => EditingOps.outline(lang, text), returnsNormally);
        }
      }
    });
  });

  group('EditingOps search and replace', () {
    test('searchInRange only matches inside the selection', () {
      const text = 'foo bar foo\nfoo';
      // Selection covers "bar foo" only.
      final m = EditingOps.searchInRange(text, 'foo', rangeStart: 4, rangeEnd: 11);
      expect(m.length, 1);
      expect(m.single.start, 8);
      expect(m.single.line, 1);
      expect(m.single.column, 9);
    });

    test('matches that straddle the range boundary are excluded', () {
      const text = 'abcdef';
      final m = EditingOps.searchInRange(text, 'cde', rangeStart: 0, rangeEnd: 4);
      expect(m, isEmpty);
      final inside = EditingOps.searchInRange(text, 'bcd', rangeStart: 1, rangeEnd: 4);
      expect(inside.length, 1);
    });

    test('regex, case sensitivity and whole-word options', () {
      const text = 'cat catalog Cat _cat cat';
      expect(EditingOps.searchInRange(text, 'cat', wholeWord: true).length, 2);
      expect(
        EditingOps.searchInRange(text, 'cat', wholeWord: true, caseSensitive: false).length,
        3,
      );
      final digits = EditingOps.searchInRange(text, r'\b\w+', regex: true);
      expect(digits.map((m) => m.text), ['cat', 'catalog', 'Cat', '_cat', 'cat']);
    });

    test('invalid regex throws FormatException', () {
      expect(
        () => EditingOps.searchInRange('abc', '(', regex: true),
        throwsFormatException,
      );
    });

    test('zero-width regex matches are skipped', () {
      final m = EditingOps.searchInRange('abc', r'x*', regex: true);
      expect(m, isEmpty);
    });

    test('empty pattern or empty range finds nothing', () {
      expect(EditingOps.searchInRange('abc', ''), isEmpty);
      expect(EditingOps.searchInRange('abc', 'a', rangeStart: 1, rangeEnd: 1), isEmpty);
    });

    test('line/column are correct on later lines and with CRLF-free text', () {
      const text = 'one\ntwo\nthree';
      final m = EditingOps.searchInRange(text, 'three');
      expect(m.single.line, 3);
      expect(m.single.column, 1);
    });

    test('replaceInRange replaces only the selection and expands groups', () {
      const text = 'a1 b2 a3';
      final r = EditingOps.replaceInRange(text, r'([a-z])(\d)', r'$2$1',
          regex: true, rangeStart: 0, rangeEnd: 5);
      expect(r.count, 2);
      expect(r.text, '1a 2b a3');
    });

    test('replaceInRange respects limit and plain mode', () {
      const text = 'x x x x';
      final r = EditingOps.replaceInRange(text, 'x', 'y', limit: 2);
      expect(r.count, 2);
      expect(r.text, 'y y x x');
      final none = EditingOps.replaceInRange(text, 'zzz', 'y');
      expect(none.count, 0);
      expect(none.text, text);
    });

    test('replaceInRange supports named groups and whole-word mode', () {
      const text = 'cat catalog cat';
      final r = EditingOps.replaceInRange(
        text,
        r'(?<word>cat)',
        r'[${word}]',
        regex: true,
        wholeWord: true,
      );
      expect(r.text, '[cat] catalog [cat]');
      expect(r.count, 2);
    });
  });

  group('EditingOps property/fuzz', () {
    // Random documents of non-empty lines; empty lines and trailing newlines
    // are covered deterministically above.
    String randomText(Random rnd) {
      final lineCount = 1 + rnd.nextInt(6);
      final lines = List.generate(lineCount, (_) {
        final len = 1 + rnd.nextInt(7);
        return String.fromCharCodes(
            List.generate(len, (_) => 97 + rnd.nextInt(5)));
      });
      return lines.join('\n');
    }

    test('move down then up restores the text for every selection', () {
      final rnd = Random(42);
      var moved = 0;
      for (var iter = 0; iter < 800; iter++) {
        final text = randomText(rnd);
        if (text.isEmpty) continue;
        final a = rnd.nextInt(text.length + 1);
        final b = rnd.nextInt(text.length + 1);
        final down = EditingOps.moveLinesDown(text, a, b);
        if (!down.changed) continue;
        moved++;
        // The moved block is selected as whole lines.
        expect(down.selectionStart,
            EditingOps.lineStartOffset(down.text, lineOf(down.text, down.selectionStart)));
        final back = EditingOps.moveLinesUp(
            down.text, down.selectionStart, down.selectionEnd);
        expect(back.text, text, reason: 'text=$text a=$a b=$b down=${down.text}');
      }
      expect(moved, greaterThan(100));
    });

    test('line-aligned selections round-trip exactly (down then up, up then down)', () {
      final rnd = Random(47);
      for (var iter = 0; iter < 500; iter++) {
        final text = randomText(rnd);
        if (text.isEmpty) continue;
        final total = EditingOps.lineCount(text);
        final l1 = rnd.nextInt(total);
        final l2 = l1 + rnd.nextInt(total - l1);
        // Whole-line selection covers every line from l1 through l2 and ends
        // at the start of the following line (or EOF).
        final start = EditingOps.lineStartOffset(text, l1);
        final end = EditingOps.lineStartOffset(text, l2 + 1);
        final down = EditingOps.moveLinesDown(text, start, end);
        if (down.changed) {
          final back = EditingOps.moveLinesUp(down.text, down.selectionStart, down.selectionEnd);
          expect(back.text, text, reason: 'text="$text" lines=$l1..$l2');
          expect(back.selectionStart, start, reason: 'text="$text" lines=$l1..$l2');
          expect(back.selectionEnd, end, reason: 'text="$text" lines=$l1..$l2');
        }
        final up = EditingOps.moveLinesUp(text, start, end);
        if (up.changed) {
          final back = EditingOps.moveLinesDown(up.text, up.selectionStart, up.selectionEnd);
          expect(back.text, text, reason: 'text="$text" lines=$l1..$l2');
          expect(back.selectionStart, start, reason: 'text="$text" lines=$l1..$l2');
          expect(back.selectionEnd, end, reason: 'text="$text" lines=$l1..$l2');
        }
      }
    });

    test('duplicateLines adds exactly the selected line count', () {
      final rnd = Random(43);
      for (var iter = 0; iter < 500; iter++) {
        final text = randomText(rnd);
        if (text.isEmpty) continue;
        final a = rnd.nextInt(text.length + 1);
        final b = a + rnd.nextInt(text.length - a + 1);
        final beforeLines = EditingOps.lineCount(text);
        final range = EditingOps.selectedLineRange(text, a, b);
        final r = EditingOps.duplicateLines(text, a, b);
        expect(EditingOps.lineCount(r.text), beforeLines + range.lineCount);
        final actual = r.text.substring(r.selectionStart, r.selectionEnd);
        final expectedBlock = text.substring(
          EditingOps.lineStartOffset(text, range.startLine),
          EditingOps.lineStartOffset(text, range.endLine + 1),
        );
        expect(actual, expectedBlock,
            reason: 'text="$text" a=$a b=$b result="${r.text}"');
      }
    });

    test('deleteLines removes exactly the selected line count', () {
      final rnd = Random(44);
      for (var iter = 0; iter < 500; iter++) {
        final text = randomText(rnd);
        if (text.isEmpty) continue;
        final a = rnd.nextInt(text.length + 1);
        final b = a + rnd.nextInt(text.length - a + 1);
        final range = EditingOps.selectedLineRange(text, a, b);
        final before = EditingOps.lineCount(text);
        final r = EditingOps.deleteLines(text, a, b);
        final expected = before - range.lineCount;
        if (r.text.isEmpty) {
          expect(expected, anyOf(0, 1),
              reason: 'text="$text" a=$a b=$b result="${r.text}"');
        } else {
          expect(EditingOps.lineCount(r.text), expected,
              reason: 'text="$text" a=$a b=$b result="${r.text}"');
        }
        expect(r.selectionStart <= r.text.length, isTrue);
        expect(r.selectionEnd <= r.text.length, isTrue);
      }
    });

    test('searchInRange matches equal filtering the full-document search', () {
      final rnd = Random(45);
      for (var iter = 0; iter < 300; iter++) {
        final text = randomText(rnd).replaceAll('\n', ' ');
        final a = rnd.nextInt(text.length + 1);
        final b = a + rnd.nextInt(text.length - a + 1);
        final all = EditingOps.searchInRange(text, 'a');
        final scoped = EditingOps.searchInRange(text, 'a', rangeStart: a, rangeEnd: b);
        final expected = all.where((m) => m.start >= a && m.end <= b).toList();
        expect(scoped.length, expected.length, reason: 'text=$text [$a,$b)');
        for (var i = 0; i < scoped.length; i++) {
          expect(scoped[i].start, expected[i].start);
        }
      }
    });

    test('replaceInRange never changes text outside the selected range', () {
      final rnd = Random(46);
      for (var iter = 0; iter < 200; iter++) {
        final text = randomText(rnd).replaceAll('\n', ' ');
        final a = rnd.nextInt(text.length + 1);
        final b = a + rnd.nextInt(text.length - a + 1);
        final r = EditingOps.replaceInRange(text, 'a', 'XYZ', rangeStart: a, rangeEnd: b);
        expect(r.text.substring(0, a), text.substring(0, a));
        // The suffix after the replaced range keeps its relative content.
        final suffixLen = text.length - b;
        expect(r.text.substring(r.text.length - suffixLen), text.substring(b));
      }
    });
  });
}
