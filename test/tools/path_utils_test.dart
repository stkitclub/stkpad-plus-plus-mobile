import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/tools/path_utils.dart';

void main() {
  group('PathUtils.isValidEntityName', () {
    test('accepts ordinary file and folder names', () {
      for (final name in ['notes.txt', 'main.dart', 'My Folder', 'şəkil.png', 'a.b.c']) {
        expect(PathUtils.isValidEntityName(name), isTrue, reason: name);
      }
    });

    test('rejects traversal, separators, reserved and illegal names', () {
      for (final name in [
        '',
        '   ',
        '.',
        '..',
        '../secret',
        'a/b',
        r'a\b',
        'a..b',
        'a:b',
        'a*b',
        'a?b',
        'a"b',
        'a<b',
        'a>b',
        'a|b',
        'a\u0000b',
        'CON',
        'con.txt',
        'NUL',
        'COM1',
        'LPT9.log',
      ]) {
        expect(PathUtils.isValidEntityName(name), isFalse, reason: name);
      }
    });
  });

  group('PathUtils.sanitizeFileName', () {
    test('replaces path separators and strips leading dots', () {
      expect(PathUtils.sanitizeFileName('  foo/bar.txt '), 'foo_bar.txt');
      expect(PathUtils.sanitizeFileName(r'a\b:c*d?.txt'), 'a_b_c_d_.txt');
      expect(PathUtils.sanitizeFileName('...hidden'), 'hidden');
    });

    test('never returns traversal or reserved names', () {
      final safe = PathUtils.sanitizeFileName('../../etc/passwd');
      expect(safe.contains('/'), isFalse);
      expect(safe.contains(r'\'), isFalse);
      expect(safe.contains('..'), isFalse);
      expect(safe, isNotEmpty);

      expect(PathUtils.sanitizeFileName('CON', fallback: 'x.txt'), 'x.txt');
      expect(PathUtils.sanitizeFileName('   ', fallback: ''), '');
    });

    test('caps very long names while keeping extension', () {
      final long = '${'a' * 200}.dart';
      final safe = PathUtils.sanitizeFileName(long);
      expect(safe.length, lessThanOrEqualTo(120));
      expect(safe.endsWith('.dart'), isTrue);
    });
  });

  group('PathUtils containment', () {
    test('normalizes separators and duplicate slashes', () {
      expect(PathUtils.normalize(r'C:\Users\a\\b'), 'C:/Users/a/b');
    });

    test('isWithinRoot accepts root itself and descendants only', () {
      expect(PathUtils.isWithinRoot('/root', '/root'), isTrue);
      expect(PathUtils.isWithinRoot('/root', '/root/a/b.txt'), isTrue);
      expect(PathUtils.isWithinRoot('/root/', '/root/a'), isTrue);
      expect(PathUtils.isWithinRoot('/root', '/root2/a'), isFalse);
      expect(PathUtils.isWithinRoot('/root', '/root/../etc/passwd'), isFalse);
      expect(PathUtils.isWithinRoot(r'C:\Work', r'C:\Work\sub\f.txt'), isTrue);
    });
  });
}
