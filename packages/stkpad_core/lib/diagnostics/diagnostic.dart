/// Severity of a [Diagnostic].
enum DiagnosticSeverity { error, warning, info }

/// A single text replacement that is part of a [DiagnosticFix].
///
/// Offsets always refer to the original (unfixed) document.
class DiagnosticEdit {
  final int offset;
  final int length;
  final String replacement;

  const DiagnosticEdit(this.offset, this.length, this.replacement);
}

/// An optional, local, automatic correction attached to a [Diagnostic].
class DiagnosticFix {
  /// Localization key describing the fix (for example `diagnostics.fix.removeComment`).
  final String titleKey;

  /// Edits to apply, in any order (they are applied back-to-front).
  final List<DiagnosticEdit> edits;

  const DiagnosticFix(this.titleKey, this.edits);
}

/// A syntax / lint problem reported by [DiagnosticsEngine].
class Diagnostic {
  final DiagnosticSeverity severity;

  /// Stable machine-readable identifier, for example `json.duplicateKey`.
  final String ruleId;

  /// Zero-based character offset where the problem starts in the source.
  final int offset;

  /// Length of the highlighted range in UTF-16 code units.
  final int length;

  /// One-based line number.
  final int line;

  /// One-based column number (in UTF-16 code units).
  final int column;

  /// Localization key of the human readable message.
  final String messageKey;

  /// Values for the `{placeholders}` inside the localized message.
  final Map<String, String> params;

  /// Optional automatic fix.
  final DiagnosticFix? fix;

  const Diagnostic({
    required this.severity,
    required this.ruleId,
    required this.offset,
    required this.length,
    required this.line,
    required this.column,
    required this.messageKey,
    this.params = const {},
    this.fix,
  });

  int get end => offset + length;

  bool get hasFix => fix != null && fix!.edits.isNotEmpty;

  /// Applies [fix] to [source] and returns the corrected document.
  ///
  /// Edits are applied from the end of the document towards the beginning so
  /// earlier offsets stay valid. Out-of-range edits are clamped defensively.
  /// When there is no fix the original [source] is returned unchanged.
  String applyFix(String source) {
    final current = fix;
    if (current == null || current.edits.isEmpty) return source;
    final sorted = [...current.edits]..sort((a, b) => b.offset.compareTo(a.offset));
    var result = source;
    for (final edit in sorted) {
      if (edit.offset < 0 || edit.offset > result.length) continue;
      final end = (edit.offset + edit.length).clamp(edit.offset, result.length);
      result = result.replaceRange(edit.offset, end, edit.replacement);
    }
    return result;
  }

  @override
  String toString() =>
      'Diagnostic(${severity.name} $ruleId $line:$column $messageKey $params)';
}
