import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/diff/line_diff.dart';

void main() {
  group('computeLineDiff', () {
    test('identical inputs produce no changes', () {
      final result = computeLineDiff('a\nb\nc', 'a\nb\nc');
      expect(result.isIdentical, isTrue);
      expect(result.addedCount, 0);
      expect(result.removedCount, 0);
      expect(result.lines.map((l) => l.kind), everyElement(DiffKind.unchanged));
    });

    test('detects additions with right line numbers', () {
      final result = computeLineDiff('a\nc', 'a\nb\nc');
      expect(result.addedCount, 1);
      expect(result.removedCount, 0);
      final added = result.lines.where((l) => l.kind == DiffKind.added);
      expect(added.single.text, 'b');
      expect(added.single.rightNumber, 2);
      expect(added.single.leftNumber, isNull);
    });

    test('detects removals with left line numbers', () {
      final result = computeLineDiff('a\nb\nc', 'a\nc');
      expect(result.addedCount, 0);
      expect(result.removedCount, 1);
      final removed = result.lines.where((l) => l.kind == DiffKind.removed);
      expect(removed.single.text, 'b');
      expect(removed.single.leftNumber, 2);
      expect(removed.single.rightNumber, isNull);
    });

    test('handles replacements and empty sides', () {
      final replaced = computeLineDiff('old', 'new');
      expect(replaced.removedCount, 1);
      expect(replaced.addedCount, 1);

      final fromEmpty = computeLineDiff('', 'a\nb');
      expect(fromEmpty.addedCount, 2);

      final toEmpty = computeLineDiff('a\nb', '');
      expect(toEmpty.removedCount, 2);
    });

    test('ignoreWhitespace treats whitespace-only differences as equal', () {
      final result = computeLineDiff(
        'a  b\nc',
        'a b\nc',
        ignoreWhitespace: true,
      );
      expect(result.isIdentical, isTrue);
    });

    test('large inputs use the linear fallback without crashing', () {
      final left = List.generate(1300, (i) => 'line $i').join('\n');
      final right = List.generate(1300, (i) => i == 700 ? 'changed' : 'line $i').join('\n');
      final result = computeLineDiff(left, right);
      expect(result.isIdentical, isFalse);
      expect(result.removedCount, 1);
      expect(result.addedCount, 1);
      final lines = result.lines;
      expect(lines.any((l) => l.kind == DiffKind.removed && l.text == 'line 700'), isTrue);
      expect(lines.any((l) => l.kind == DiffKind.added && l.text == 'changed'), isTrue);
    });
  });
}
