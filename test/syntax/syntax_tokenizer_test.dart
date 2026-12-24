import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stkpad_mobile/core/syntax/language_spec.dart';
import 'package:stkpad_mobile/core/syntax/syntax_highlighter.dart';
import 'package:stkpad_mobile/core/syntax/syntax_tokenizer.dart';
import 'package:stkpad_mobile/core/theme/app_themes.dart';

SyntaxToken tokenAt(
  CodeLanguage lang,
  String source,
  String needle, {
  int occurrence = 0,
}) {
  var idx = -1;
  for (var k = 0; k <= occurrence; k++) {
    idx = source.indexOf(needle, idx + 1);
    if (idx < 0) throw StateError('needle "$needle" not found');
  }
  final tokens = tokenizeSyntax(lang, source);
  for (final t in tokens) {
    if (t.start <= idx && idx < t.end) return t;
  }
  throw StateError('no token covers $idx');
}

void main() {
  group('tokenizeSyntax invariants', () {
    test('empty and plain text', () {
      expect(tokenizeSyntax(CodeLanguage.python, ''), isEmpty);
      final plain = tokenizeSyntax(CodeLanguage.plainText, 'hello (x) = 1');
      expect(plain, hasLength(1));
      expect(plain.single.kind, SyntaxTokenKind.plain);
      expect(plain.single.start, 0);
      expect(plain.single.end, 13);
    });

    test('tokens cover the whole source contiguously for every language', () {
      const samples = <CodeLanguage, String>{
        CodeLanguage.plainText: 'just text',
        CodeLanguage.python:
            '@decorator\ndef foo(x):\n    """doc ( )"""\n    return f"{x}"  # c',
        CodeLanguage.javascript:
            'const x = 42; // note\nfunction greet(name) { return "hi"; }',
        CodeLanguage.typescript:
            'interface Foo<T> { readonly items: Array<string>; }',
        CodeLanguage.html:
            '<div class="box">Hi &amp;</div><!-- c -->',
        CodeLanguage.css:
            '@media screen { .box { color: #ff00aa; width: 14px; } }',
        CodeLanguage.c: '#include <stdio.h>\n#define MAX 10\nint main() { return 0; }',
        CodeLanguage.cpp:
            'template <typename T>\nclass Box { T value; };',
        CodeLanguage.java: 'public class Main { public static void main(String[] a) {} }',
        CodeLanguage.csharp: 'public record User(string Name);',
        CodeLanguage.php: '<?php #[Attr]\n\$a = "x"; // c\nfunction f() {}',
        CodeLanguage.sql:
            'SELECT "col", name FROM users WHERE id = 1; -- comment',
        CodeLanguage.json: '{"name": "x", "ok": true, "n": 1}',
        CodeLanguage.xml: '<root id="1"><item/></root>',
        CodeLanguage.markdown:
            '# Title\n**bold** [link](http://x)\n> quote\n- item\n',
        CodeLanguage.yaml: 'name: value # note\ntags:\n  - one\nok: true',
        CodeLanguage.bash:
            '#!/bin/bash\necho "\$HOME" # hi\nif [ -f x ]; then echo ok; fi',
      };

      for (final entry in samples.entries) {
        final source = entry.value;
        final tokens = tokenizeSyntax(entry.key, source);
        expect(tokens, isNotEmpty, reason: '${entry.key}');
        var cursor = 0;
        for (final t in tokens) {
          expect(t.start, cursor, reason: '${entry.key} gap/overlap at $cursor');
          expect(t.end, greaterThan(t.start), reason: '${entry.key} empty token');
          expect(t.end, lessThanOrEqualTo(source.length));
          cursor = t.end;
        }
        expect(cursor, source.length, reason: '${entry.key} uncovered tail');
      }
    });
  });

  group('tokenizeSyntax per language', () {
    test('JavaScript: keywords, numbers, functions, comments, strings', () {
      const src =
          'const x = 42; // note\nfunction greet(name) { return "hi"; }';
      expect(tokenAt(CodeLanguage.javascript, src, 'const').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.javascript, src, '42').kind,
          SyntaxTokenKind.number);
      expect(tokenAt(CodeLanguage.javascript, src, 'note').textIn(src),
          '// note');
      expect(tokenAt(CodeLanguage.javascript, src, 'note').kind,
          SyntaxTokenKind.comment);
      expect(tokenAt(CodeLanguage.javascript, src, 'greet').kind,
          SyntaxTokenKind.functionName);
      expect(tokenAt(CodeLanguage.javascript, src, 'name').kind,
          SyntaxTokenKind.plain);
      expect(tokenAt(CodeLanguage.javascript, src, '"hi"').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.javascript, src, 'return').kind,
          SyntaxTokenKind.keyword);
    });

    test('comment markers inside strings stay strings', () {
      const src = 'const url = "http://example.com/?a=1"; // real';
      expect(tokenAt(CodeLanguage.javascript, src, 'http').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.javascript, src, 'http').textIn(src),
          '"http://example.com/?a=1"');
      expect(tokenAt(CodeLanguage.javascript, src, 'real').kind,
          SyntaxTokenKind.comment);
    });

    test('JavaScript: comparison and generic angle brackets are not JSX tags',
        () {
      const cmp = 'if (a<b && c>d) return 1;';
      expect(tokenAt(CodeLanguage.javascript, cmp, '<').kind,
          SyntaxTokenKind.operator);
      expect(tokenAt(CodeLanguage.javascript, cmp, 'b').kind,
          SyntaxTokenKind.plain);
      expect(tokenAt(CodeLanguage.javascript, cmp, '<').textIn(cmp), '<');

      const jsx = 'const el = <div className="a">{x}</div>;';
      expect(tokenAt(CodeLanguage.javascript, jsx, 'div').textIn(jsx), '<div');
      expect(tokenAt(CodeLanguage.javascript, jsx, 'div').kind,
          SyntaxTokenKind.tag);
      expect(tokenAt(CodeLanguage.javascript, jsx, 'className').kind,
          SyntaxTokenKind.attribute);
      expect(tokenAt(CodeLanguage.javascript, jsx, '"a"').kind,
          SyntaxTokenKind.string);

      const ts = 'const m: Map<string, number> = new Map();';
      expect(tokenAt(CodeLanguage.typescript, ts, '<').kind,
          SyntaxTokenKind.operator);
      expect(tokenAt(CodeLanguage.typescript, ts, 'string').kind,
          SyntaxTokenKind.keyword);
      expect(
        tokenAt(CodeLanguage.typescript, ts, 'Map').kind,
        SyntaxTokenKind.typeName,
      );
    });

    test('TypeScript interface and type names', () {
      const src = 'interface Foo<T> { readonly items: Array<string>; }';
      expect(tokenAt(CodeLanguage.typescript, src, 'interface').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.typescript, src, 'Foo').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.typescript, src, 'readonly').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.typescript, src, 'items').kind,
          SyntaxTokenKind.key);
      expect(tokenAt(CodeLanguage.typescript, src, 'Array').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.typescript, src, 'string').kind,
          SyntaxTokenKind.keyword);
    });

    test('Python: decorators, def names, triple strings, f-strings, comments',
        () {
      const src =
          '@app.route\ndef foo(x):\n    """doc ( )"""\n    return f"{x}"  # c\nprint(len(x))';
      expect(tokenAt(CodeLanguage.python, src, '@app.route').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.python, src, 'def').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.python, src, 'foo').kind,
          SyntaxTokenKind.functionName);
      expect(tokenAt(CodeLanguage.python, src, 'doc').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.python, src, 'doc').textIn(src),
          '"""doc ( )"""');
      expect(tokenAt(CodeLanguage.python, src, 'f"{x}"').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.python, src, '# c').kind,
          SyntaxTokenKind.comment);
      expect(tokenAt(CodeLanguage.python, src, 'print').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.python, src, 'len').kind,
          SyntaxTokenKind.keyword);
    });

    test('C/C++: preprocessor, include header, #define type, function names',
        () {
      const src = '#include <stdio.h>\n#define MAX 10\nint main() { return 0; }';
      expect(tokenAt(CodeLanguage.c, src, '#include').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.c, src, '<stdio.h>').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.c, src, '#define').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.c, src, 'MAX').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.c, src, '10').kind,
          SyntaxTokenKind.number);
      expect(tokenAt(CodeLanguage.c, src, 'main').kind,
          SyntaxTokenKind.functionName);
      expect(tokenAt(CodeLanguage.c, src, '0').kind,
          SyntaxTokenKind.number);
    });

    test('HTML: tags, attributes, strings, entities, comments', () {
      const src = '<div class="box">Hi &amp;</div><!-- c -->';
      expect(tokenAt(CodeLanguage.html, src, '<div').kind, SyntaxTokenKind.tag);
      expect(tokenAt(CodeLanguage.html, src, 'class').kind,
          SyntaxTokenKind.attribute);
      expect(tokenAt(CodeLanguage.html, src, 'box').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.html, src, 'Hi').kind,
          SyntaxTokenKind.plain);
      expect(tokenAt(CodeLanguage.html, src, '&amp;').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.html, src, '</div').kind,
          SyntaxTokenKind.tag);
      expect(tokenAt(CodeLanguage.html, src, '<!-- c -->').kind,
          SyntaxTokenKind.comment);
    });

    test('CSS: at-rules, selectors, properties, hex colors, units', () {
      const src = '@media screen { .box { color: #ff00aa; width: 14px; } }';
      expect(tokenAt(CodeLanguage.css, src, '@media').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.css, src, 'box').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.css, src, 'color').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.css, src, '#ff00aa').kind,
          SyntaxTokenKind.number);
      expect(tokenAt(CodeLanguage.css, src, '14').kind,
          SyntaxTokenKind.number);
      expect(tokenAt(CodeLanguage.css, src, 'px').kind,
          SyntaxTokenKind.typeName);

      const withComment = 'a { /* note */ color: red; }';
      expect(tokenAt(CodeLanguage.css, withComment, 'note').textIn(withComment),
          '/* note */');
      expect(tokenAt(CodeLanguage.css, withComment, 'note').kind,
          SyntaxTokenKind.comment);
    });

    test('JSON: keys, strings, literals, numbers', () {
      const src = '{"name": "x", "ok": true, "n": 1}';
      expect(tokenAt(CodeLanguage.json, src, '"name"').kind,
          SyntaxTokenKind.key);
      expect(tokenAt(CodeLanguage.json, src, '"x"').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.json, src, 'true').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.json, src, '1').kind,
          SyntaxTokenKind.number);
    });

    test('YAML: keys, values, comments, literals', () {
      const src = 'name: value # note\ntags:\n  - one\nok: true';
      expect(tokenAt(CodeLanguage.yaml, src, 'name').kind,
          SyntaxTokenKind.key);
      expect(tokenAt(CodeLanguage.yaml, src, 'value').kind,
          SyntaxTokenKind.plain);
      expect(tokenAt(CodeLanguage.yaml, src, 'note').textIn(src), '# note');
      expect(tokenAt(CodeLanguage.yaml, src, 'note').kind,
          SyntaxTokenKind.comment);
      expect(tokenAt(CodeLanguage.yaml, src, 'tags').kind,
          SyntaxTokenKind.key);
      expect(tokenAt(CodeLanguage.yaml, src, 'one').kind,
          SyntaxTokenKind.plain);
      expect(tokenAt(CodeLanguage.yaml, src, 'true').kind,
          SyntaxTokenKind.keyword);
    });

    test('SQL: case-insensitive keywords, quoted identifiers, comments', () {
      const src = 'SELECT "col", name FROM users WHERE id = 1; -- comment';
      expect(tokenAt(CodeLanguage.sql, src, 'SELECT').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.sql, src, '"col"').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.sql, src, 'name').kind,
          SyntaxTokenKind.plain);
      expect(tokenAt(CodeLanguage.sql, src, 'FROM').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.sql, src, 'WHERE').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.sql, src, '1').kind,
          SyntaxTokenKind.number);
      expect(tokenAt(CodeLanguage.sql, src, 'comment').textIn(src),
          '-- comment');
      expect(tokenAt(CodeLanguage.sql, src, 'comment').kind,
          SyntaxTokenKind.comment);

      const lower = 'select id from t where x = 2';
      expect(tokenAt(CodeLanguage.sql, lower, 'select').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.sql, lower, 'from').kind,
          SyntaxTokenKind.keyword);
    });

    test('Markdown: heading, bold, link, quote, list', () {
      const src = '# Title\n**bold** [link](http://x)\n> quote\n- item\n';
      expect(tokenAt(CodeLanguage.markdown, src, 'Title').textIn(src),
          '# Title');
      expect(tokenAt(CodeLanguage.markdown, src, 'Title').kind,
          SyntaxTokenKind.heading);
      expect(tokenAt(CodeLanguage.markdown, src, '**bold**').kind,
          SyntaxTokenKind.bold);
      expect(tokenAt(CodeLanguage.markdown, src, '[link](http://x)').kind,
          SyntaxTokenKind.link);
      expect(tokenAt(CodeLanguage.markdown, src, 'quote').kind,
          SyntaxTokenKind.comment);
      expect(tokenAt(CodeLanguage.markdown, src, '-').kind,
          SyntaxTokenKind.operator);
      expect(tokenAt(CodeLanguage.markdown, src, 'item').kind,
          SyntaxTokenKind.plain);
    });

    test('Bash: shebang comment, strings, variables, keywords', () {
      const src =
          '#!/bin/bash\necho "\$HOME" \${USER} # hi\nif [ -f x ]; then echo ok; fi';
      expect(tokenAt(CodeLanguage.bash, src, '/bin/bash').kind,
          SyntaxTokenKind.comment);
      expect(tokenAt(CodeLanguage.bash, src, 'echo').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.bash, src, '"\$HOME"').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.bash, src, r'${USER}').kind,
          SyntaxTokenKind.variable);
      expect(tokenAt(CodeLanguage.bash, src, 'hi').textIn(src), '# hi');
      expect(tokenAt(CodeLanguage.bash, src, 'hi').kind,
          SyntaxTokenKind.comment);
      expect(tokenAt(CodeLanguage.bash, src, 'if').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.bash, src, 'then').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.bash, src, 'fi').kind,
          SyntaxTokenKind.keyword);
    });

    test('PHP: open tag, attributes, variables, comments, function names', () {
      const src = '<?php #[Attr]\n\$a = "x"; // c\nfunction f() {}';
      expect(tokenAt(CodeLanguage.php, src, '<?php').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.php, src, '#[Attr]').kind,
          SyntaxTokenKind.typeName);
      expect(tokenAt(CodeLanguage.php, src, r'$a').kind,
          SyntaxTokenKind.variable);
      expect(tokenAt(CodeLanguage.php, src, '"x"').kind,
          SyntaxTokenKind.string);
      expect(tokenAt(CodeLanguage.php, src, '// c').kind,
          SyntaxTokenKind.comment);
      expect(tokenAt(CodeLanguage.php, src, 'function').kind,
          SyntaxTokenKind.keyword);
      expect(tokenAt(CodeLanguage.php, src, 'f(').kind,
          SyntaxTokenKind.functionName);
    });
  });

  group('SyntaxHighlightingController', () {
    late BuildContext context;
    late CodeSyntaxPalette palette;

    Future<void> pumpHost(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.build(AppThemeId.dark),
          home: Builder(
            builder: (ctx) {
              context = ctx;
              palette = Theme.of(ctx).extension<CodeSyntaxPalette>()!;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    }

    List<TextSpan> flatten(TextSpan root) {
      final out = <TextSpan>[];
      void walk(InlineSpan span) {
        if (span is TextSpan) {
          if (span.text != null) out.add(span);
          for (final child in span.children ?? const <InlineSpan>[]) {
            walk(child);
          }
        }
      }

      walk(root);
      return out;
    }

    testWidgets('colors keywords, numbers, strings and comments from palette',
        (tester) async {
      await pumpHost(tester);
      final controller = SyntaxHighlightingController(
        text: 'const x = 42; // note\nreturn "hi";',
        language: CodeLanguage.javascript,
      );
      final root = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontFamily: 'monospace'),
        withComposing: false,
      );
      final spans = flatten(root);
      Color? colorOf(String text) =>
          spans.firstWhere((s) => s.text == text).style?.color;

      expect(colorOf('const'), palette.keyword);
      expect(colorOf('42'), palette.number);
      expect(colorOf('"hi"'), palette.string);
      expect(colorOf('// note'), palette.comment);
      expect(colorOf('return'), palette.keyword);
      expect(colorOf('x'), palette.plainText);
    });

    testWidgets('highlights matching bracket pair only when tokenized',
        (tester) async {
      await pumpHost(tester);
      final controller = SyntaxHighlightingController(
        text: 'foo(bar)',
        language: CodeLanguage.javascript,
      );
      // Cursor just after '('.
      controller.selection = const TextSelection.collapsed(offset: 4);
      var root = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontFamily: 'monospace'),
        withComposing: false,
      );
      var spans = flatten(root);
      final bracketBg = palette.bracketMatch.withValues(alpha: 0.45);
      Color? bgOf(String text) =>
          spans.firstWhere((s) => s.text == text).style?.backgroundColor;
      expect(bgOf('('), bracketBg);
      expect(bgOf(')'), bracketBg);
      expect(bgOf('bar'), isNot(bracketBg));

      // A bracket inside a comment must not pair with real code brackets.
      final commented = SyntaxHighlightingController(
        text: 'foo( // )\n',
        language: CodeLanguage.javascript,
      )..selection = const TextSelection.collapsed(offset: 4);
      root = commented.buildTextSpan(
        context: context,
        style: const TextStyle(fontFamily: 'monospace'),
        withComposing: false,
      );
      spans = flatten(root);
      expect(
        spans.any((s) => s.style?.backgroundColor == bracketBg),
        isFalse,
      );
    });

    testWidgets('applies live search highlight and clears it', (tester) async {
      await pumpHost(tester);
      final controller = SyntaxHighlightingController(
        text: 'alpha beta alpha',
        language: CodeLanguage.plainText,
      );
      controller.setSearchHighlight(query: 'alpha');
      var root = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontFamily: 'monospace'),
        withComposing: false,
      );
      var spans = flatten(root);
      final matches = spans
          .where((s) => s.style?.backgroundColor == palette.searchHighlight)
          .toList();
      expect(matches.map((s) => s.text).join(), 'alphaalpha');

      controller.clearSearchHighlight();
      root = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontFamily: 'monospace'),
        withComposing: false,
      );
      spans = flatten(root);
      expect(
        spans.any((s) => s.style?.backgroundColor == palette.searchHighlight),
        isFalse,
      );
    });

    testWidgets('plain text without search stays a single unstyled span',
        (tester) async {
      await pumpHost(tester);
      final controller = SyntaxHighlightingController(
        text: 'hello (world)',
        language: CodeLanguage.plainText,
      );
      final root = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontFamily: 'monospace'),
        withComposing: false,
      );
      expect(root.text, 'hello (world)');
      expect(root.children, isNull);
    });

    testWidgets('large files still highlight around the caret', (tester) async {
      await pumpHost(tester);
      final source = List.filled(9000, 'const a = 1; // note').join('\n');
      expect(source.length, greaterThan(120000));
      final controller = SyntaxHighlightingController(
        text: source,
        language: CodeLanguage.javascript,
      );
      final root = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontFamily: 'monospace'),
        withComposing: false,
      );
      final spans = root.children!.cast<TextSpan>().toList();
      expect(spans.map((s) => s.text).join(), source);
      expect(
        spans.any(
          (s) => s.text == 'const' && s.style?.color == palette.keyword,
        ),
        isTrue,
      );
      expect(
        spans.any(
          (s) => s.text == '// note' && s.style?.color == palette.comment,
        ),
        isTrue,
      );
    });
  });
}
