import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/syntax/language_spec.dart';
import 'package:stkpad_mobile/core/syntax/syntax_highlighter.dart';

void main() {
  group('comment syntax metadata', () {
    test('line comment prefixes are language accurate', () {
      expect(CodeLanguage.python.lineCommentPrefix, '#');
      expect(CodeLanguage.yaml.lineCommentPrefix, '#');
      expect(CodeLanguage.bash.lineCommentPrefix, '#');
      expect(CodeLanguage.sql.lineCommentPrefix, '--');
      expect(CodeLanguage.javascript.lineCommentPrefix, '//');
      expect(CodeLanguage.php.lineCommentPrefix, '//');
      // CSS has no // line comments; markup/json have no line comment token.
      expect(CodeLanguage.css.lineCommentPrefix, isNull);
      expect(CodeLanguage.html.lineCommentPrefix, isNull);
      expect(CodeLanguage.xml.lineCommentPrefix, isNull);
      expect(CodeLanguage.markdown.lineCommentPrefix, isNull);
      expect(CodeLanguage.json.lineCommentPrefix, isNull);
    });

    test('block comment families', () {
      expect(CodeLanguage.css.usesSlashBlockComment, isTrue);
      expect(CodeLanguage.sql.usesSlashBlockComment, isTrue);
      expect(CodeLanguage.html.usesHtmlComments, isTrue);
      expect(CodeLanguage.xml.usesHtmlComments, isTrue);
      expect(CodeLanguage.markdown.usesHtmlComments, isTrue);
      expect(CodeLanguage.python.usesSlashBlockComment, isFalse);
      expect(CodeLanguage.python.usesHtmlComments, isFalse);
    });
  });

  group('isLineCommentToken', () {
    test('CSS hex colors and // are not comments', () {
      expect(isLineCommentToken(CodeLanguage.css, '#0071FE', atLineStart: true), isFalse);
      expect(isLineCommentToken(CodeLanguage.css, '// note', atLineStart: true), isFalse);
    });

    test('C/C++ # directives are not comments', () {
      expect(isLineCommentToken(CodeLanguage.c, '#include <stdio.h>', atLineStart: true),
          isFalse);
      expect(isLineCommentToken(CodeLanguage.cpp, '#define X 1', atLineStart: true),
          isFalse);
      expect(isLineCommentToken(CodeLanguage.cpp, '// real comment', atLineStart: false),
          isTrue);
    });

    test('Markdown # is a heading only at line start', () {
      expect(isLineCommentToken(CodeLanguage.markdown, '# Heading', atLineStart: true),
          isTrue);
      expect(isLineCommentToken(CodeLanguage.markdown, '# not heading', atLineStart: false),
          isFalse);
      expect(isLineCommentToken(CodeLanguage.markdown, '// text', atLineStart: false),
          isFalse);
    });

    test('hash and dash comments only in their languages', () {
      expect(isLineCommentToken(CodeLanguage.python, '# x', atLineStart: false), isTrue);
      expect(isLineCommentToken(CodeLanguage.yaml, '# x', atLineStart: false), isTrue);
      expect(isLineCommentToken(CodeLanguage.bash, '# x', atLineStart: true), isTrue);
      expect(isLineCommentToken(CodeLanguage.php, '# x', atLineStart: true), isTrue);
      expect(isLineCommentToken(CodeLanguage.python, '// x', atLineStart: true), isFalse);
      expect(isLineCommentToken(CodeLanguage.sql, '-- x', atLineStart: false), isTrue);
      expect(isLineCommentToken(CodeLanguage.javascript, '-- x', atLineStart: false),
          isFalse);
      expect(isLineCommentToken(CodeLanguage.css, '--x', atLineStart: false), isFalse);
    });
  });

  group('isBlockCommentToken', () {
    test('slash blocks only where supported', () {
      expect(isBlockCommentToken(CodeLanguage.css, '/* x */'), isTrue);
      expect(isBlockCommentToken(CodeLanguage.javascript, '/* x */'), isTrue);
      expect(isBlockCommentToken(CodeLanguage.sql, '/* x */'), isTrue);
      expect(isBlockCommentToken(CodeLanguage.python, '/* x */'), isFalse);
      expect(isBlockCommentToken(CodeLanguage.html, '/* x */'), isFalse);
    });

    test('HTML blocks only in html/xml/markdown', () {
      expect(isBlockCommentToken(CodeLanguage.html, '<!-- x -->'), isTrue);
      expect(isBlockCommentToken(CodeLanguage.xml, '<!-- x -->'), isTrue);
      expect(isBlockCommentToken(CodeLanguage.markdown, '<!-- x -->'), isTrue);
      expect(isBlockCommentToken(CodeLanguage.javascript, '<!-- x -->'), isFalse);
      expect(isBlockCommentToken(CodeLanguage.python, '<!-- x -->'), isFalse);
    });
  });

  group('code language metadata', () {
    test('extension detection', () {
      expect(CodeLanguageX.detectFromFileName('main.py'), CodeLanguage.python);
      expect(CodeLanguageX.detectFromFileName('app.TS'), CodeLanguage.typescript);
      expect(CodeLanguageX.detectFromFileName('page.html'), CodeLanguage.html);
      expect(CodeLanguageX.detectFromFileName('style.css'), CodeLanguage.css);
      expect(CodeLanguageX.detectFromFileName('query.sql'), CodeLanguage.sql);
      expect(CodeLanguageX.detectFromFileName('data.json'), CodeLanguage.json);
      expect(CodeLanguageX.detectFromFileName('README.md'), CodeLanguage.markdown);
      expect(CodeLanguageX.detectFromFileName('config.yaml'), CodeLanguage.yaml);
      expect(CodeLanguageX.detectFromFileName('run.sh'), CodeLanguage.bash);
      expect(CodeLanguageX.detectFromFileName('noext'), CodeLanguage.plainText);
      expect(CodeLanguageX.detectFromFileName('trailing.'), CodeLanguage.plainText);
    });

    test('key roundtrip and preview support', () {
      for (final lang in CodeLanguage.values) {
        expect(CodeLanguageX.fromKey(lang.key), lang);
        expect(lang.badge, isNotEmpty);
        expect(lang.l10nKey, 'languages.${lang.key}');
      }
      expect(CodeLanguage.markdown.supportsPreview, isTrue);
      expect(CodeLanguage.html.supportsPreview, isTrue);
      expect(CodeLanguage.json.supportsPreview, isFalse);
      expect(CodeLanguageX.fromKey('nope'), CodeLanguage.plainText);
    });
  });
}
