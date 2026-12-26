/// Type of change for a single diff row.
enum DiffKind { unchanged, added, removed }

class DiffLine {
  const DiffLine({
    required this.kind,
    required this.text,
    this.leftNumber,
    this.rightNumber,
  });

  final DiffKind kind;
  final String text;
  final int? leftNumber;
  final int? rightNumber;
}

class DiffResult {
  const DiffResult({
    required this.lines,
    required this.addedCount,
    required this.removedCount,
  });

  final List<DiffLine> lines;
  final int addedCount;
  final int removedCount;

  bool get isIdentical => addedCount == 0 && removedCount == 0;
}

/// Computes a clean line-by-line diff using LCS (with fallback for very large files).
DiffResult computeLineDiff(
  String leftText,
  String rightText, {
  bool ignoreWhitespace = false,
}) {
  final leftLines = leftText.split('\n');
  final rightLines = rightText.split('\n');

  String norm(String s) => ignoreWhitespace ? s.trim().replaceAll(RegExp(r'\s+'), ' ') : s;

  final n = leftLines.length;
  final m = rightLines.length;

  // Guard memory on huge files (> 1200x1200 cells)
  if (n * m > 1440000) {
    final result = <DiffLine>[];
    final maxLen = n > m ? n : m;
    var added = 0;
    var removed = 0;
    for (var i = 0; i < maxLen; i++) {
      final hasL = i < n;
      final hasR = i < m;
      if (hasL && hasR && norm(leftLines[i]) == norm(rightLines[i])) {
        result.add(DiffLine(
          kind: DiffKind.unchanged,
          text: leftLines[i],
          leftNumber: i + 1,
          rightNumber: i + 1,
        ));
      } else {
        if (hasL) {
          result.add(DiffLine(
            kind: DiffKind.removed,
            text: leftLines[i],
            leftNumber: i + 1,
          ));
          removed++;
        }
        if (hasR) {
          result.add(DiffLine(
            kind: DiffKind.added,
            text: rightLines[i],
            rightNumber: i + 1,
          ));
          added++;
        }
      }
    }
    return DiffResult(lines: result, addedCount: added, removedCount: removed);
  }

  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      if (norm(leftLines[i]) == norm(rightLines[j])) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        final a = dp[i + 1][j];
        final b = dp[i][j + 1];
        dp[i][j] = a >= b ? a : b;
      }
    }
  }

  final out = <DiffLine>[];
  var i = 0;
  var j = 0;
  var added = 0;
  var removed = 0;

  while (i < n && j < m) {
    if (norm(leftLines[i]) == norm(rightLines[j])) {
      out.add(DiffLine(
        kind: DiffKind.unchanged,
        text: leftLines[i],
        leftNumber: i + 1,
        rightNumber: j + 1,
      ));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      out.add(DiffLine(
        kind: DiffKind.removed,
        text: leftLines[i],
        leftNumber: i + 1,
      ));
      removed++;
      i++;
    } else {
      out.add(DiffLine(
        kind: DiffKind.added,
        text: rightLines[j],
        rightNumber: j + 1,
      ));
      added++;
      j++;
    }
  }
  while (i < n) {
    out.add(DiffLine(kind: DiffKind.removed, text: leftLines[i], leftNumber: i + 1));
    removed++;
    i++;
  }
  while (j < m) {
    out.add(DiffLine(kind: DiffKind.added, text: rightLines[j], rightNumber: j + 1));
    added++;
    j++;
  }

  return DiffResult(lines: out, addedCount: added, removedCount: removed);
}
