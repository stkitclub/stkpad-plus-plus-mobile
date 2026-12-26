import 'dart:math';

import 'package:stkpad_core/stkpad_core.dart';
import 'package:test/test.dart';

DiagnosticsResult run(CodeLanguage lang, String source, {bool jsonc = false}) =>
    DiagnosticsEngine.analyze(lang, source, jsonc: jsonc);

List<String> rules(CodeLanguage lang, String source, {bool jsonc = false}) =>
    run(lang, source, jsonc: jsonc).diagnostics.map((d) => d.ruleId).toList();

/// Asserts that valid code produces no diagnostics at all.
void expectClean(CodeLanguage lang, String source, {String? reason}) {
  final r = run(lang, source);
  expect(r.diagnostics, isEmpty, reason: reason ?? r.diagnostics.join('\n'));
}

void main() {
  group('JSON', () {
    test('valid documents produce nothing', () {
      expectClean(CodeLanguage.json, '''
{
  "name": "STKPad++",
  "version": "1.2.0",
  "ready": true,
  "count": -12.5e+3,
  "empty": {},
  "list": [1, 2.5, 0, -0.25, "a\\n\\t\\"\\\\\\/\\b\\f\\r\\u0041"],
  "nested": {"a": [{"b": null}]}
}
''');
      expectClean(CodeLanguage.json, '[]');
      expectClean(CodeLanguage.json, '{}');
      expectClean(CodeLanguage.json, '"text"');
      expectClean(CodeLanguage.json, 'true');
      expectClean(CodeLanguage.json, '42');
    });

    test('duplicate key is a warning with the key name', () {
      final r = run(CodeLanguage.json, '{"a": 1, "a": 2}');
      expect(r.diagnostics, hasLength(1));
      expect(r.diagnostics.single.ruleId, 'json.duplicateKey');
      expect(r.diagnostics.single.severity, DiagnosticSeverity.warning);
      expect(r.diagnostics.single.params['key'], 'a');
      expect(r.diagnostics.single.line, 1);
      expect(r.diagnostics.single.column, 10);
      expect(r.errorCount, 0);
      expect(r.warningCount, 1);
    });

    test('nested duplicate keys in different objects are allowed', () {
      expectClean(CodeLanguage.json, '{"a": {"x": 1}, "b": {"x": 2}}');
    });

    test('trailing comma in object and array is a warning with removal fix', () {
      for (final src in ['{"a": 1,}', '{"a": 1,\n}', '[1, 2, ]', '[1,\n]']) {
        final r = run(CodeLanguage.json, src);
        expect(r.diagnostics, hasLength(1), reason: src);
        final d = r.diagnostics.single;
        expect(d.ruleId, 'json.trailingComma', reason: src);
        expect(d.severity, DiagnosticSeverity.warning);
        expect(d.fix?.titleKey, 'diagnostics.fix.removeTrailingComma');
        final fixed = d.applyFix(src);
        expect(run(CodeLanguage.json, fixed).diagnostics, isEmpty,
            reason: 'fix for $src produced $fixed');
        expect(RegExp(r',\s*[\]}]').hasMatch(fixed), isFalse,
            reason: 'fix for $src produced $fixed');
      }
    });

    test('comments in strict mode are errors with a remove-comment fix', () {
      const src = '{\n  // note\n  "a": 1,\n  /* block */ "b": 2\n}';
      final r = run(CodeLanguage.json, src);
      expect(rules(CodeLanguage.json, src),
          ['json.commentNotAllowed', 'json.commentNotAllowed']);
      expect(r.diagnostics.every((d) => d.severity == DiagnosticSeverity.error),
          isTrue);
      var fixed = src;
      for (final d in r.diagnostics.reversed) {
        expect(d.fix?.titleKey, 'diagnostics.fix.removeComment');
        fixed = d.applyFix(fixed);
      }
      expectClean(CodeLanguage.json, fixed);
    });

    test('JSONC accepts comments; trailing comma stays a warning', () {
      final clean = run(
          CodeLanguage.json, '{\n // c\n "a": 1, /* b */\n "b": [1, 2]\n}', jsonc: true);
      expect(clean.diagnostics, isEmpty);
      final tc = run(CodeLanguage.json, '{"a": 1, // c\n}', jsonc: true);
      expect(tc.diagnostics.map((d) => d.ruleId), ['json.trailingComma']);
      expect(tc.errorCount, 0);
    });

    test('invalid escapes are reported with the escape text', () {
      final r = run(CodeLanguage.json, r'{"a": "x\q", "b": "\u12G4", "c": "\u0041"}');
      expect(rules(CodeLanguage.json, r'{"a": "x\q", "b": "\u12G4", "c": "\u0041"}'),
          ['json.invalidEscape', 'json.invalidEscape']);
      expect(r.diagnostics[0].params['escape'], r'\q');
      expect(r.diagnostics[1].params['escape'], r'\u12G4');
    });

    test('raw control characters inside strings are errors', () {
      expect(rules(CodeLanguage.json, '{"a": "x\ty"}'), ['json.controlCharacter']);
      // A raw newline ends the string; the subsequent cascade is expected but
      // the first, most relevant finding is still the control character.
      final broken = '{"a": "line\nbreak"}';
      expect(rules(CodeLanguage.json, broken), contains('json.controlCharacter'));
      final control = run(CodeLanguage.json, broken).diagnostics
          .firstWhere((d) => d.ruleId == 'json.controlCharacter');
      expect(broken.codeUnitAt(control.offset), 0x0A);
    });

    test('unterminated string is an error', () {
      expect(rules(CodeLanguage.json, '{"a": "abc'), contains('json.unterminatedString'));
    });

    test('invalid numbers', () {
      for (final num in ['01', '1.', '.5', '+2', '1e', '0x10', '1_000', '-']) {
        final r = rules(CodeLanguage.json, '{"a": $num}');
        expect(r, contains('json.invalidNumber'), reason: num);
      }
      expectClean(CodeLanguage.json, '{"a": [0, -0, 1e10, 1E-10, 3.14, 0.0]}');
    });

    test('invalid literals', () {
      expect(rules(CodeLanguage.json, '{"a": tru}'), ['json.invalidLiteral']);
      expect(rules(CodeLanguage.json, '{"a": True}'), ['json.invalidLiteral']);
      expect(rules(CodeLanguage.json, '[nul]'), ['json.invalidLiteral']);
    });

    test('structural errors: colon, comma, key, value, trailing content', () {
      expect(rules(CodeLanguage.json, '{"a" 1}'), contains('json.expectedColon'));
      expect(rules(CodeLanguage.json, '{"a": 1 "b": 2}'),
          contains('json.expectedComma'));
      expect(rules(CodeLanguage.json, '[1 2]'), contains('json.expectedComma'));
      expect(rules(CodeLanguage.json, '{1: 2}'), contains('json.expectedKey'));
      expect(rules(CodeLanguage.json, '{"a": }'), contains('json.expectedValue'));
      expect(rules(CodeLanguage.json, '{"a": 1} trailing'),
          ['json.trailingContent']);
      expect(run(CodeLanguage.json, '{"a": 1} trailing').diagnostics.single.params['token'],
          'trailing');
      // An empty document stays quiet (new file); whitespace-only is flagged.
      expectClean(CodeLanguage.json, '');
      expect(rules(CodeLanguage.json, '  '), ['json.unexpectedEnd']);
      expect(rules(CodeLanguage.json, '{"a": '), contains('json.unexpectedEnd'));
    });

    test('deep nesting is capped and never overflows the stack', () {
      final deep = '${'[' * 5000}1${']' * 5000}';
      final sw = Stopwatch()..start();
      final r = run(CodeLanguage.json, deep);
      sw.stop();
      expect(r.diagnostics.map((d) => d.ruleId), ['json.tooDeeplyNested']);
      expect(r.diagnostics.single.params['limit'], '128');
      expect(sw.elapsedMilliseconds, lessThan(3000));
    });

    test('thousands of unclosed brackets are capped at 200', () {
      final sw = Stopwatch()..start();
      final r = run(CodeLanguage.json, '[' * 100000);
      sw.stop();
      // The depth guard stops at 128 instead of emitting 100k unclosed-bracket
      // errors, and the scan stays fast.
      expect(r.diagnostics.map((d) => d.ruleId), ['json.tooDeeplyNested']);
      expect(sw.elapsedMilliseconds, lessThan(3000));
    });
  });

  group('YAML', () {
    test('valid documents produce nothing', () {
      expectClean(CodeLanguage.yaml, '''
# comment
name: STKPad++
version: 1.2
nested:
  list:
    - one
    - two
    - key: value
  block: |
    line one
    line two
  folded: >
    folded text
anchor: &base
  x: 1
merged:
  <<: *base
  y: 2
flow: {a: 1, b: [2, 3]}
quoted: "hello: world"
single: 'it''s'
url: http://example.com/#frag
''');
    });

    test('duplicate key is an error located on the second key', () {
      final r = run(CodeLanguage.yaml, 'a: 1\nb: 2\na: 3\n');
      expect(r.diagnostics.single.ruleId, 'yaml.duplicateKey');
      expect(r.diagnostics.single.line, 3);
      expect(r.diagnostics.single.column, 1);
    });

    test('unclosed quote is a syntax error', () {
      final r = run(CodeLanguage.yaml, 'a: "hello\n');
      expect(r.diagnostics.single.ruleId, 'yaml.syntax');
      expect(r.diagnostics.single.messageKey, 'diagnostics.yamlSyntax');
      expect(r.diagnostics.single.params['message'], isNotEmpty);
    });

    test('bad indentation and tab indentation', () {
      final bad = run(CodeLanguage.yaml, 'a:\n  b: 1\n c: 2\n');
      expect(bad.diagnostics, isNotEmpty);
      final tab = run(CodeLanguage.yaml, 'a:\n\tb: 1\n');
      expect(tab.diagnostics.map((d) => d.ruleId), ['yaml.tabIndent']);
      expect(tab.diagnostics.single.line, 2);
    });

    test('undefined alias', () {
      expect(rules(CodeLanguage.yaml, 'a: *missing\n'), ['yaml.undefinedAlias']);
    });

    test('multiple documents', () {
      expect(rules(CodeLanguage.yaml, 'a: 1\n---\nb: 2\n'),
          ['yaml.multipleDocuments']);
    });
  });

  group('XML', () {
    test('valid documents produce nothing', () {
      expectClean(CodeLanguage.xml, '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE root [<!ENTITY x "y">]>
<!-- comment -->
<root xmlns:h="urn:x" a='single' b="double &amp; more">
  <h:child><![CDATA[ raw <tag> & stuff ]]></h:child>
  <empty/>
  <?pi data?>
</root>
''');
    });

    test('mismatched closing tag reports expected and found names', () {
      final r = run(CodeLanguage.xml, '<a><b></a>');
      expect(r.diagnostics.single.ruleId, 'xml.mismatchedTag');
      expect(r.diagnostics.single.params, {'expected': 'b', 'found': 'a'});
    });

    test('unclosed tag', () {
      final r = run(CodeLanguage.xml, '<root><b></b>');
      expect(r.diagnostics.single.ruleId, 'xml.unclosedTag');
      expect(r.diagnostics.single.params['tag'], 'root');
    });

    test('unclosed attribute quote is reported as attributeQuote', () {
      final r = run(CodeLanguage.xml, '<a x="1></a>');
      expect(r.diagnostics.single.ruleId, 'xml.attributeQuote');
      expect(r.diagnostics.single.severity, DiagnosticSeverity.error);
    });

    test('other syntax errors carry the parser message', () {
      final r = run(CodeLanguage.xml, '<a x=1/>');
      expect(r.diagnostics.single.ruleId, 'xml.syntax');
      expect(r.diagnostics.single.params['message'], isNotEmpty);
    });
  });

  group('HTML', () {
    test('valid HTML5 with optional end tags, raw text and SVG produces nothing', () {
      expectClean(CodeLanguage.html, '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Test <title></title>
  <style>.a > .b { content: "}"; }</style>
  <script>
    if (a < b && c > d) { const s = "</div>"; }
  </script>
</head>
<body>
  <!-- comment -->
  <p>One
  <p>Two with <span>inline</p>
  <ul><li>a<li>b</ul>
  <table><thead><tr><th>H<tbody><tr><td>1<td>2</table>
  <img src="x.png"><br><hr>
  <svg viewBox="0 0 10 10"><path d="M0 0"/></svg>
  <textarea>a < b <div></textarea>
</body>
</html>
''');
    });

    test('unclosed tags', () {
      final r = run(CodeLanguage.html, '<div><span>x');
      expect(r.diagnostics.map((d) => d.params['tag']), ['div', 'span']);
    });

    test('mismatched and unmatched closing tags', () {
      final mismatch = run(CodeLanguage.html, '<div><span></div>');
      expect(mismatch.diagnostics.single.ruleId, 'html.mismatchedTag');
      expect(mismatch.diagnostics.single.params,
          {'expected': 'span', 'found': 'div'});
      final unmatched = run(CodeLanguage.html, '<div></div></span>');
      expect(unmatched.diagnostics.single.ruleId, 'html.unmatchedClose');
      expect(unmatched.diagnostics.single.params['tag'], 'span');
    });

    test('unterminated tag, raw text and comment', () {
      expect(rules(CodeLanguage.html, '<div class="x"'),
          ['html.unterminatedTag']);
      expect(rules(CodeLanguage.html, '<script>var x = 1;'),
          ['html.unclosedTag']);
      expect(rules(CodeLanguage.html, '<!-- oops'),
          ['html.unterminatedComment']);
    });
  });

  group('JavaScript / TypeScript', () {
    test('valid scripts produce nothing', () {
      expectClean(CodeLanguage.javascript, r'''
// comment with { bracket
const re = /ab+c/gi;
const cls = /[)\]}]/;
const x = (a + b) / 2;
const y = a / b / c;
const obj = { class: 1, default: 2, "key": [1, 2, 3] };
if (x) {
  console.log(`hi ${name} ${a ? `${b}` : "c"} \` escaped ${ {k: 1}.k }`);
} else if (re.test("abc")) {
  obj?.method?.(1, 2);
}
for (let i = 0; i < 10; i++) { total += i / 2; }
function f(a = {}) { return [a, ...rest]; }
''');
      expectClean(CodeLanguage.typescript, r'''
interface A<T> { x: T; }
type B = A<string> | null;
const f = (a: number): string => `${a}`;
const g = <T,>(x: T): T => x;
enum E { A, B }
console.log(f(1) as string);
''');
    });

    test('unterminated block comment, strings and templates', () {
      expect(rules(CodeLanguage.javascript, '/* hello'),
          ['js.comment']);
      expect(rules(CodeLanguage.javascript, 'const s = "abc\nconst t = 1;'),
          ['js.string']);
      expect(rules(CodeLanguage.javascript, "const s = 'abc"),
          ['js.string']);
      expect(rules(CodeLanguage.javascript, r'const s = `abc ${x}'),
          ['js.string']);
      expect(run(CodeLanguage.javascript, 'let ok = 1;\n/* never closed')
          .diagnostics.single.line, 2);
    });

    test('bracket balance: mismatched, unexpected close and unclosed', () {
      expect(rules(CodeLanguage.javascript, 'function f() { if (a { return [1, 2); }'),
          ['js.bracket']);
      expect(run(CodeLanguage.javascript, 'function f() { if (a { return [1, 2); }')
          .diagnostics.single.params, {'expected': ']', 'found': ')'});
      expect(rules(CodeLanguage.javascript, 'const a = 1);'), ['js.bracket']);
      expect(run(CodeLanguage.javascript, 'const a = 1);')
          .diagnostics.single.messageKey, 'diagnostics.unexpectedClose');
      expect(rules(CodeLanguage.javascript, 'function f() { return [1, 2];'),
          ['js.bracket']);
    });

    test('arrow directly after a control statement is an error', () {
      final a = run(CodeLanguage.javascript, 'if (x) => y');
      expect(a.diagnostics.single.ruleId, 'js.arrowAfterControl');
      expect(a.diagnostics.single.params['keyword'], 'if');
      final b = run(CodeLanguage.javascript, 'while (x) => { }');
      expect(b.diagnostics.single.params['keyword'], 'while');
      final c = run(CodeLanguage.javascript, 'if => y');
      expect(c.diagnostics.single.ruleId, 'js.arrowAfterControl');
      expectClean(CodeLanguage.javascript, 'const f = (x) => x; if (x) { y(); }');
    });

    test('JSX/TSX-looking files stay silent', () {
      expectClean(CodeLanguage.javascript,
          '''const el = <div className="x">Don't panic</div>;
const self = <Item value={1} />;''');
      expectClean(CodeLanguage.typescript, 'const el = <Card title="it\'s">ok</App>;');
    });
  });

  group('Python', () {
    test('valid modules produce nothing', () {
      expectClean(CodeLanguage.python, r'''
#!/usr/bin/env python3
"""Module docstring
    with odd indentation and 'quotes' and { braces
"""
import os


def decorator(fn):
    return fn


@decorator
class Service(object):
    """Doc."""

    LIMIT = 10

    async def fetch(self, items):
        result = {
            'a': [1, 2, 3],
            "b": (4, 5),
        }
        if items:
            for item in items:
                if item > 0: result.append(item)
                elif item == 0:
                    continue
                else:
                    pass
        elif items is None:
            return None
        else:
            with open("file.txt") as fh:
                data = fh.read()
            try:
                total = sum([
                    x for x in range(self.LIMIT)
                    if x % 2 == 0
                ])
            except (ValueError, TypeError) as exc:
                raise RuntimeError("bad") from exc
            finally:
                total = total + 1 \
                    + 2
            return (
                result,
                total,
                items[1:3],
                {},
                [],
            )
        return result

    def one_liners(self, x):
        if x: return 1
        while x: x -= 1
        for i in [1, 2]: print(i)
        return {'k': 'v'}[ 'k' ] if x else None
''');
    });

    test('mixed tabs and spaces in indentation', () {
      final r = run(CodeLanguage.python, 'def f():\n\t x = 1\n\treturn x\n');
      expect(r.diagnostics.first.ruleId, 'python.indentation');
      expect(r.diagnostics.first.messageKey, 'diagnostics.pyMixedIndentation');
      expect(r.diagnostics.first.line, 2);
    });

    test('missing indented block after a colon header', () {
      for (final header in ['def f():', 'if x:', 'for i in y:', 'while x:', 'class A:', 'with x:', 'try:']) {
        final keyword = header.split(' ').first.replaceAll(':', '');
        final r = run(CodeLanguage.python, '$header\nprint(1)\n');
        expect(r.diagnostics, isNotEmpty, reason: header);
        expect(r.diagnostics.first.messageKey,
            'diagnostics.pyExpectedIndentedBlock',
            reason: header);
        expect(r.diagnostics.first.params['keyword'], keyword, reason: header);
      }
      final eof = run(CodeLanguage.python, 'if x:\n    y = 1\nelse:\n');
      expect(eof.diagnostics.single.messageKey,
          'diagnostics.pyExpectedIndentedBlock');
      expect(eof.diagnostics.single.params['keyword'], 'else');
    });

    test('unexpected indent and unmatched dedent', () {
      final un = run(CodeLanguage.python, 'x = 1\n    y = 2\n');
      expect(un.diagnostics.single.messageKey, 'diagnostics.pyUnexpectedIndent');
      final de = run(CodeLanguage.python, 'if x:\n        a = 1\n    b = 2\n');
      expect(de.diagnostics.map((d) => d.messageKey),
          contains('diagnostics.pyUnmatchedDedent'));
    });

    test('triple-quoted and single-line strings must terminate', () {
      expect(rules(CodeLanguage.python, 'x = """abc\ndef\n'), ['python.string']);
      expect(rules(CodeLanguage.python, "x = '''abc"), ['python.string']);
      expect(rules(CodeLanguage.python, 'x = "abc\ny = 1\n'), ['python.string']);
    });

    test('bracket balance', () {
      expect(rules(CodeLanguage.python, 'x = foo(1, [2, 3)\n'), ['python.bracket']);
      expect(rules(CodeLanguage.python, 'x = (1 + 2\n'), ['python.bracket']);
      expect(rules(CodeLanguage.python, 'x = 1 + 2)\n'), ['python.bracket']);
    });

    test('comments and strings never trigger indentation checks', () {
      expectClean(CodeLanguage.python, '''
if True:
    # comment at odd indent
        # deeper comment
    pass
x = """
no indent checks in here
  at all
"""
''');
    });
  });

  group('C / C++ / C# / Java / PHP', () {
    test('valid C with preprocessor conditionals produces nothing', () {
      expectClean(CodeLanguage.c, r'''
#include <stdio.h>
#include "local.h"
#define MAX(a, b) ((a) > (b) ? (a) : (b))
#if defined(DEBUG) && !defined(NDEBUG)
int level = 1;
#elif defined(NDEBUG)
int level = 2;
#else
int level = 3;
#endif
int main(void) {
  /* comment with { and "quote */
  // line comment with }
  char *s = "/* not a comment */ }";
  char c = '}';
  int n = level;
  if (n > 0) {
    n = MAX(n, 2);
  }
  return n;
}
''');
    });

    test('valid C++ raw strings and digit separators produce nothing', () {
      expectClean(CodeLanguage.cpp, r'''
#include <string>
const char* a = R"xy({ } )( " )xy";
const char* b = R"(simple )";
auto c = u8R"delim(raw " ) inside )delim";
auto n = 1'000'000 + 0xFF'FF;
auto s = std::string("ok");
int main() { return 0; }
''');
    });

    test('valid C# with verbatim, interpolated and raw strings produces nothing', () {
      expectClean(CodeLanguage.csharp, r'''
using System;
#region Demo
class P {
  static void Main() {
    var path = @"C:\temp\ ""quoted""
next line";
    var msg = $"Value: {dict["key"]} and {{brace}}";
    var nested = $"{string.Join(", ", items)}";
    var raw = """
      raw "quotes" { } ) 
      """;
    var combined = $@"x {a} y";
    var ch = '}';
    Console.WriteLine(msg);
  }
}
#endregion
''');
      expectClean(CodeLanguage.csharp, '''
#region R
#if DEBUG
class A { void M() { } }
#else
class A { void M() { } }
#endif
#endregion
''');
    });

    test('valid Java text blocks and annotations produce nothing', () {
      expectClean(CodeLanguage.java, r'''
package demo;
import java.util.*;
@Override
public class A {
  @SuppressWarnings("unchecked")
  public static void main(String[] args) {
    String s = """
        hello " {" ;
        """;
    char c = '{';
    String t = "x";
    if (args.length > 0) { System.out.println(s + t + c); }
  }
}
''');
    });

    test('valid PHP islands, heredoc and comments produce nothing', () {
      expectClean(CodeLanguage.php, r'''
<html><body>
<?php if ($x) { ?><p>Hi</p><?php } else { echo "no"; } ?>
<?php
#[Attribute]
class A {
  public function f() {
    $s = "a { b";
    $h = <<<EOT
      text { [ $x
      EOT;
    $n = <<<'NOW'
      raw $x {
      NOW;
    // comment it's }
    # hash comment {
    return $this->g($s, $h, $n);
  }
}
?>
</body></html>
''');
      expectClean(CodeLanguage.php, '<div>plain html only</div>');
    });

    test('unterminated block comments and strings', () {
      for (final lang in [CodeLanguage.c, CodeLanguage.cpp, CodeLanguage.csharp, CodeLanguage.java]) {
        expect(rules(lang, 'class A { /* oops'), contains('c.comment'),
            reason: lang.name);
      }
      expect(rules(CodeLanguage.php, '<?php /* oops'), contains('c.comment'));
      expect(rules(CodeLanguage.c, 'const char *s = "abc;\nint x = 1;'),
          ['c.string']);
      expect(rules(CodeLanguage.csharp, 'var s = @"abc'), ['c.string']);
      // An unterminated string/text block swallows the rest of the file, so
      // the unclosed `{` is also reported; the string error must be present.
      expect(rules(CodeLanguage.java, 'class A { String s = """abc }'),
          contains('c.string'));
      expect(rules(CodeLanguage.java, 'class A { String s = """abc'),
          contains('c.string'));
      expect(rules(CodeLanguage.php, '<?php\n\$h = <<<EOT\n  text\n'),
          ['c.string']);
    });

    test('bracket balance', () {
      final mismatch = 'int main() { if (x { return 0; }';
      final r = run(CodeLanguage.c, mismatch);
      expect(r.diagnostics.map((d) => d.ruleId), ['c.bracket', 'c.bracket']);
      expect(r.diagnostics.map((d) => d.params['char']), ['{', '(']);
      expect(rules(CodeLanguage.c, 'int main() { if (x) { return 0; }'),
          ['c.bracket']);
      expect(rules(CodeLanguage.java, 'class A { void f() { if (x) { } }'), ['c.bracket']);
      expect(rules(CodeLanguage.php, '<?php function f() { echo 1;'), ['c.bracket']);
      expect(rules(CodeLanguage.c, 'int x = 1);'), ['c.bracket']);
    });

    test('preprocessor conditionals must be closed and not stray', () {
      final unclosed = run(CodeLanguage.c, '#if A\nint x;\n');
      expect(unclosed.diagnostics.map((d) => d.ruleId), ['preprocessor.unclosed']);
      expect(unclosed.diagnostics.single.params['directive'], '#if');
      final cs = run(CodeLanguage.csharp, '#if DEBUG\nclass A { }\n');
      expect(cs.diagnostics.map((d) => d.ruleId), ['preprocessor.unclosed']);
      final stray = run(CodeLanguage.cpp, '#endif\nint x;\n');
      expect(stray.diagnostics.map((d) => d.ruleId), ['preprocessor.unexpected']);
      expect(stray.diagnostics.single.params['directive'], '#endif');
      // Directives inside block comments and strings are not directives.
      expectClean(CodeLanguage.c, '/*\n#if X\n*/\nconst char *s = "#if Y";\n');
    });

    test('alternative preprocessor branches are balanced independently', () {
      expectClean(CodeLanguage.c, '''
#if A
void f(void) {
#else
void f(void) {
#endif
  int x = 1;
}
''');
    });

    test('arrow directly after control statement', () {
      final r = run(CodeLanguage.c, 'void f(int x) { if (x) => x; }');
      expect(r.diagnostics.single.ruleId, 'c.arrowAfterControl');
      expect(r.diagnostics.single.params['keyword'], 'if');
    });
  });

  group('CSS', () {
    test('valid stylesheets produce nothing', () {
      expectClean(CodeLanguage.css, r'''
@charset "utf-8";
@import url("http://example.com/x.css");
:root { --accent: #ff00aa; }
@media (min-width: 600px) {
  .box, #footer::after {
    content: "}";
    background: url(http://x/y.png);
    color: #abc;
    border-color: rgba(0, 0, 0, .5);
    margin: -.5rem;
    transition: all .2s ease-in-out;
  }
}
@keyframes spin {
  from { transform: rotate(0deg); }
  to { transform: rotate(360deg); }
}
/* comment with { */
''');
    });

    test('block, comment and string balance', () {
      expect(rules(CodeLanguage.css, '.a { color: red;'), ['css.bracket']);
      expect(rules(CodeLanguage.css, '.a { color: red; } /* oops'), ['css.comment']);
      expect(rules(CodeLanguage.css, '.a { content: "abc\n}'), ['css.string']);
      expect(rules(CodeLanguage.css, '.a { color: red; } }'), ['css.bracket']);
    });

    test('block at-rules require a brace block', () {
      final r = run(CodeLanguage.css, '@media screen and (max-width: 600px);\n.a { color: red; }');
      expect(r.diagnostics.single.ruleId, 'css.atRule');
      expect(r.diagnostics.single.params['name'], 'media');
      expect(rules(CodeLanguage.css, '@supports (display: grid)'),
          ['css.atRule']);
      expect(rules(CodeLanguage.css, '@keyframes spin'), ['css.atRule']);
      expectClean(CodeLanguage.css, '@layer base, theme;\n@import "a.css";');
    });
  });

  group('SQL', () {
    test('valid statements produce nothing', () {
      expectClean(CodeLanguage.sql, r'''
-- line comment with ( and '
SELECT u.id, COUNT(*) AS n, 'it''s' AS label
FROM users u
WHERE u.name = 'it''s' AND u.age BETWEEN 18 AND 65
GROUP BY u.id
ORDER BY n DESC; /* block */
UPDATE t SET a = 'x' WHERE id IN (SELECT id FROM b WHERE x = "col");
INSERT INTO logs (msg) VALUES ('ok');
SELECT 1; SELECT now(); SELECT NULL; SELECT 1, 2; SELECT 1 AS x; SELECT 2 * 3;
SELECT 'multi
line string' FROM dual;
SELECT `weird``name` FROM `tbl`;
''');
    });

    test('SELECT with a column list but no FROM is a warning', () {
      final r = run(CodeLanguage.sql, 'SELECT name, age;');
      expect(r.diagnostics.single.ruleId, 'sql.selectMissingFrom');
      expect(r.diagnostics.single.severity, DiagnosticSeverity.warning);
      expect(r.diagnostics.single.messageKey, 'diagnostics.sqlSelectMissingFrom');
      expect(rules(CodeLanguage.sql, 'SELECT *;'), ['sql.selectMissingFrom']);
      expect(rules(CodeLanguage.sql, 'SELECT id'), ['sql.selectMissingFrom']);
      expect(rules(CodeLanguage.sql, 'SELECT DISTINCT a, b;'),
          ['sql.selectMissingFrom']);
      expectClean(CodeLanguage.sql, 'SELECT a FROM t; SELECT a, b FROM u;');
      expectClean(CodeLanguage.sql, 'SELECT a FROM t UNION SELECT b FROM u;');
    });

    test('parentheses, strings, identifiers and comments', () {
      expect(rules(CodeLanguage.sql, 'SELECT * FROM (SELECT 1;'), ['sql.bracket']);
      expect(rules(CodeLanguage.sql, 'SELECT 1) FROM t;'), ['sql.bracket']);
      expect(rules(CodeLanguage.sql, "SELECT 'abc FROM t;"), ['sql.string']);
      expect(rules(CodeLanguage.sql, 'SELECT "abc FROM t;'), ['sql.identifier']);
      expect(rules(CodeLanguage.sql, 'SELECT 1; /* oops /* nested */'), ['sql.comment']);
      expectClean(CodeLanguage.sql, 'SELECT 1; /* nested /* ok */ done */');
    });
  });

  group('Engine behaviour and robustness', () {
    test('unsupported languages return an empty unsupported result', () {
      for (final lang in [CodeLanguage.plainText, CodeLanguage.markdown, CodeLanguage.bash]) {
        final r = run(lang, '"unclosed ( { [');
        expect(r.diagnostics, isEmpty, reason: lang.name);
        expect(r.supported, isFalse, reason: lang.name);
      }
      for (final lang in [CodeLanguage.json, CodeLanguage.yaml, CodeLanguage.xml,
        CodeLanguage.html, CodeLanguage.javascript, CodeLanguage.typescript,
        CodeLanguage.python, CodeLanguage.c, CodeLanguage.cpp, CodeLanguage.csharp,
        CodeLanguage.java, CodeLanguage.php, CodeLanguage.css, CodeLanguage.sql]) {
        expect(DiagnosticsEngine.supports(lang), isTrue, reason: lang.name);
      }
    });

    test('every diagnostic is well-formed', () {
      final samples = <CodeLanguage, String>{
        CodeLanguage.json: '{"a": 1, "a": 2,}',
        CodeLanguage.yaml: 'a: 1\na: 2\n',
        CodeLanguage.xml: '<a><b></a>',
        CodeLanguage.html: '<div><span></div>',
        CodeLanguage.javascript: 'if (x) => {',
        CodeLanguage.python: 'def f():\nreturn 1\n',
        CodeLanguage.c: '#if X\nint main() { /* ',
        CodeLanguage.css: '@media x; .a { content: "x\n',
        CodeLanguage.sql: 'SELECT a, b FROM (SELECT 1;',
      };
      for (final entry in samples.entries) {
        final source = entry.value;
        final r = run(entry.key, source);
        expect(r.diagnostics, isNotEmpty, reason: entry.key.name);
        for (final d in r.diagnostics) {
          expect(d.ruleId, isNotEmpty);
          expect(d.messageKey, startsWith('diagnostics.'));
          expect(d.offset, inInclusiveRange(0, source.length));
          expect(d.offset + d.length, inInclusiveRange(0, source.length));
          expect(d.line, greaterThanOrEqualTo(1));
          expect(d.column, greaterThanOrEqualTo(1));
        }
        // Sorted by offset.
        for (var k = 1; k < r.diagnostics.length; k++) {
          expect(r.diagnostics[k - 1].offset,
              lessThanOrEqualTo(r.diagnostics[k].offset));
        }
      }
    });

    test('line and column are accurate for CRLF and LF sources', () {
      for (final eol in ['\n', '\r\n']) {
        final src = ['{', '  "a": 1,', '  "a": 2', '}'].join(eol);
        final d = run(CodeLanguage.json, src).diagnostics.single;
        expect(d.ruleId, 'json.duplicateKey');
        expect(d.line, 3);
        expect(d.column, 3);
        expect(src.substring(d.offset, d.offset + 1), '"');
      }
    });

    test('leading BOM is tolerated and offsets still point into the source', () {
      final clean = '\uFEFF{"a": [1, 2, 3]}\r\n';
      expectClean(CodeLanguage.json, clean);
      expectClean(CodeLanguage.yaml, '\uFEFFa: 1\nb: 2\n');
      final bad = '\uFEFF{\r\n  "a": tru\r\n}';
      final d = run(CodeLanguage.json, bad).diagnostics.single;
      expect(d.ruleId, 'json.invalidLiteral');
      expect(d.line, 2);
      expect(d.column, 8);
      expect(bad.substring(d.offset, d.offset + d.length), 'tru');
    });

    test('result is deterministic and capped at 200', () {
      final many = '[${List.filled(300, '{"a": 1,}').join(',')}]';
      final r1 = run(CodeLanguage.json, many);
      final r2 = run(CodeLanguage.json, many);
      expect(r1.diagnostics.length, 200);
      expect(r1.truncated, isTrue);
      expect(r2.diagnostics.length, 200);
      expect(r2.truncated, isTrue);
      expect(r1.errorCount, 0);
      expect(r1.warningCount, 200);
      expect(r1.diagnostics.every((d) => d.ruleId == 'json.trailingComma'), isTrue);
      expect(r1.diagnostics.last.offset, r2.diagnostics.last.offset);
    });

    test('limit parameter caps diagnostics and reports truncation', () {
      final r = DiagnosticsEngine.analyze(CodeLanguage.json, '{"a": 1,}', limit: 1);
      expect(r.diagnostics, hasLength(1));
      expect(r.truncated, isFalse);
      final many = '[${List.filled(10, '{"a": 1,}').join(',')}]';
      final capped = DiagnosticsEngine.analyze(CodeLanguage.json, many, limit: 3);
      expect(capped.diagnostics, hasLength(3));
      expect(capped.truncated, isTrue);
      expect(capped.diagnostics.every((d) => d.ruleId == 'json.trailingComma'), isTrue);
    });

    test('applyFix is safe for missing or out-of-range edits', () {
      const src = 'abc';
      const noFix = Diagnostic(
        severity: DiagnosticSeverity.error,
        ruleId: 'x.y',
        offset: 0,
        length: 1,
        line: 1,
        column: 1,
        messageKey: 'diagnostics.jsonExpectedComma',
      );
      expect(noFix.hasFix, isFalse);
      expect(noFix.applyFix(src), src);
      final weird = DiagnosticFix('diagnostics.fix.removeTrailingComma', const [
        DiagnosticEdit(100, 5, 'zzz'),
        DiagnosticEdit(1, 99, 'X'),
        DiagnosticEdit(-3, 1, 'Y'),
        DiagnosticEdit(2, 1, 'Z'),
      ]);
      final withFix = Diagnostic(
        severity: DiagnosticSeverity.warning,
        ruleId: 'x.y',
        offset: 0,
        length: 1,
        line: 1,
        column: 1,
        messageKey: 'diagnostics.jsonExpectedComma',
        fix: weird,
      );
      // Offset 1..3 replaced with X, then offset 2 (now out of range) skipped.
      expect(withFix.applyFix(src), 'aX');
    });

    test('random fuzz across all languages never throws or hangs', () {
      final rng = Random(20261226);
      const alphabets = <String>[
        '{}[]()<>"\'`/*#-:;,.\n\r\t \\@\$!?=+&|%^~',
        'abcXYZ019 _-',
        'əğışçöüАБВгдеёжзийклмнопрстуфхцчшщъыьэюя中文😀\uFEFF',
      ];
      final langs = [
        CodeLanguage.json, CodeLanguage.yaml, CodeLanguage.xml,
        CodeLanguage.html, CodeLanguage.javascript, CodeLanguage.typescript,
        CodeLanguage.python, CodeLanguage.c, CodeLanguage.cpp,
        CodeLanguage.csharp, CodeLanguage.java, CodeLanguage.php,
        CodeLanguage.css, CodeLanguage.sql,
      ];
      final sw = Stopwatch()..start();
      for (final lang in langs) {
        for (var iter = 0; iter < 60; iter++) {
          final len = rng.nextInt(400);
          final buffer = StringBuffer();
          for (var k = 0; k < len; k++) {
            final alphabet = alphabets[rng.nextInt(alphabets.length)];
            final runes = alphabet.runes.toList();
            buffer.writeCharCode(runes[rng.nextInt(runes.length)]);
          }
          final src = buffer.toString();
          final r = DiagnosticsEngine.analyze(lang, src,
              jsonc: rng.nextBool());
          expect(r.diagnostics.length,
              lessThanOrEqualTo(DiagnosticsEngine.maxDiagnostics),
              reason: '${lang.name} fuzz #$iter');
          for (final d in r.diagnostics) {
            expect(d.offset, inInclusiveRange(0, src.length));
            expect(d.offset + d.length, inInclusiveRange(0, src.length));
            expect(d.line, greaterThanOrEqualTo(1));
            expect(d.column, greaterThanOrEqualTo(1));
          }
        }
      }
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(30000));
    });

    test('a ~10 MB JSON file is analysed within a bounded time', () {
      final buffer = StringBuffer('[');
      const item = '{"id": 12345, "name": "STKPad++ item", "ok": true, "tags": [1, 2.5, "x"]}';
      var size = 1;
      var count = 0;
      while (size < 10 * 1024 * 1024) {
        if (count > 0) buffer.write(',');
        buffer.write(item);
        size += item.length + 1;
        count++;
      }
      buffer.write(']');
      final src = buffer.toString();
      expect(src.length, greaterThan(9 * 1024 * 1024));
      final sw = Stopwatch()..start();
      final r = run(CodeLanguage.json, src);
      sw.stop();
      expect(r.diagnostics, isEmpty);
      expect(sw.elapsedMilliseconds, lessThan(30000));
    });

    test('large invalid C and HTML inputs stay capped and fast', () {
      final sw = Stopwatch()..start();
      final c = List.filled(4000, 'int f() { if (x) { return 1; } /* ok */ }\n').join();
      expectClean(CodeLanguage.c, c);
      final broken = List.filled(2000, 'function f() { return (1;\n').join();
      final r = run(CodeLanguage.javascript, broken);
      expect(r.diagnostics.length, lessThanOrEqualTo(200));
      expect(r.truncated, isTrue);
      final html = List.filled(4000, '<div><span>x</span></div>\n').join();
      expectClean(CodeLanguage.html, html);
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(20000));
    });
  });
}
