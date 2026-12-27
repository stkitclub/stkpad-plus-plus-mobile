import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/formatters/code_formatters.dart';
import 'package:stkpad_mobile/core/syntax/language_spec.dart';

void main() {
  group('SaveFormatter', () {
    test('pretty-prints JSON only when valid and changed', () {
      expect(
        SaveFormatter.format('{"a":1,"b":[2,3]}', CodeLanguage.json),
        '{\n  "a": 1,\n  "b": [\n    2,\n    3\n  ]\n}\n',
      );
      expect(
        SaveFormatter.format(
          '{"a":1}',
          CodeLanguage.json,
          indentSize: 4,
        ),
        '{\n    "a": 1\n}\n',
      );
      expect(SaveFormatter.format('{broken', CodeLanguage.json), isNull);
      expect(
        SaveFormatter.format('{\n  "a": 1\n}\n', CodeLanguage.json),
        isNull,
      );
    });

    test('formats HTML, XML and SQL and ignores unsupported languages', () {
      expect(
        SaveFormatter.format('<div><p>Hello</p></div>', CodeLanguage.html),
        MarkupFormatter.format('<div><p>Hello</p></div>'),
      );
      expect(
        SaveFormatter.format('<root><item/></root>',
            CodeLanguage.xml, indentSize: 4),
        MarkupFormatter.format(
          '<root><item/></root>',
          indentSize: 4,
          isHtml: false,
        ),
      );
      expect(
        SaveFormatter.format('select a from t', CodeLanguage.sql),
        SqlFormatter.format('select a from t'),
      );
      expect(SaveFormatter.format('print(1)', CodeLanguage.python), isNull);
      expect(SaveFormatter.format('plain', CodeLanguage.plainText), isNull);
    });
  });
}
