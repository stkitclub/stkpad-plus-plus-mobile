import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/tools/search_replacer.dart';

void main() {
  group('SearchReplacer.expandReplacement', () {
    Match matchOf(String source, String pattern) =>
        RegExp(pattern).firstMatch(source)!;

    test('leaves plain replacements untouched', () {
      final m = matchOf('abc', r'b');
      expect(SearchReplacer.expandReplacement('XYZ', m), 'XYZ');
    });

    test('expands numbered, whole-match, escaped and named groups', () {
      final m = matchOf('John Smith', r'(?<first>\w+) (?<last>\w+)');
      expect(SearchReplacer.expandReplacement(r'$2, $1', m), 'Smith, John');
      expect(SearchReplacer.expandReplacement(r'$0 / $&', m), 'John Smith / John Smith');
      expect(SearchReplacer.expandReplacement(r'$$1', m), r'$1');
      expect(SearchReplacer.expandReplacement(r'${last}, ${first}', m), 'Smith, John');
    });

    test('falls back to one-digit groups and keeps unknown groups literal', () {
      final m = matchOf('ab', r'(a)');
      expect(SearchReplacer.expandReplacement(r'$10', m), 'a0');
      expect(SearchReplacer.expandReplacement(r'$9', m), r'$9');
      expect(SearchReplacer.expandReplacement(r'${nope}', m), r'${nope}');
      expect(SearchReplacer.expandReplacement(r'trailing $', m), r'trailing $');
    });
  });

  group('SearchReplacer.replaceFirstNonEmpty', () {
    test('replaces first non-empty match with captures', () {
      final result = SearchReplacer.replaceFirstNonEmpty(
        'John Smith and Jane Doe',
        RegExp(r'(\w+) (\w+)'),
        r'$2 $1',
      );
      expect(result, 'Smith John and Jane Doe');
    });

    test('skips zero-width matches instead of inserting text', () {
      final result = SearchReplacer.replaceFirstNonEmpty(
        'abcxx',
        RegExp(r'x*'),
        'Y',
      );
      expect(result, 'abcY');
      expect(SearchReplacer.replaceFirstNonEmpty('abc', RegExp(r'^'), 'Y'), isNull);
      expect(SearchReplacer.replaceFirstNonEmpty('abc', RegExp(r'z'), 'Y'), isNull);
    });
  });

  group('SearchReplacer.replaceAllNonEmpty', () {
    test('replaces every non-empty match in one pass', () {
      final result = SearchReplacer.replaceAllNonEmpty(
        'a1 b2 c3',
        RegExp(r'([a-z])(\d)'),
        r'$2$1',
      );
      expect(result.text, '1a 2b 3c');
      expect(result.count, 3);
    });

    test('zero-width matches are preserved without inflating count', () {
      final result = SearchReplacer.replaceAllNonEmpty(
        'ab',
        RegExp(r'a|(?=b)'),
        'X',
      );
      expect(result.text, 'Xb');
      expect(result.count, 1);
    });

    test('handles lookahead/lookbehind against full document context', () {
      final result = SearchReplacer.replaceAllNonEmpty(
        'foo bar foo baz',
        RegExp(r'ba[rz](?= foo)'),
        'QUX',
      );
      expect(result.text, 'foo QUX foo baz');
      expect(result.count, 1);
    });
  });
}
