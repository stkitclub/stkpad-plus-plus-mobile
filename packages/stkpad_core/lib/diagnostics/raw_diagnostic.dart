import 'diagnostic.dart';

/// Internal diagnostic produced by a scanner before line/column resolution.
class RawDiagnostic {
  final DiagnosticSeverity severity;
  final String ruleId;
  final int offset;
  final int length;
  final String messageKey;
  final Map<String, String> params;
  final DiagnosticFix? fix;

  const RawDiagnostic(
    this.severity,
    this.ruleId,
    this.offset,
    this.length,
    this.messageKey, {
    this.params = const {},
    this.fix,
  });
}

/// Collects raw diagnostics while enforcing a hard cap so a pathological file
/// can never produce an unbounded result list.
class RawDiagnosticSink {
  /// Maximum number of diagnostics kept. The scanners abort early once the cap
  /// is reached: [truncated] becomes true and further reports are ignored.
  final int limit;
  final List<RawDiagnostic> _items = [];
  bool truncated = false;

  RawDiagnosticSink(this.limit);

  int get length => _items.length;

  bool get isFull => _items.length >= limit;

  void add(
    DiagnosticSeverity severity,
    String ruleId,
    int offset,
    int length,
    String messageKey, {
    Map<String, String> params = const {},
    DiagnosticFix? fix,
  }) {
    if (_items.length >= limit) {
      truncated = true;
      return;
    }
    _items.add(RawDiagnostic(
      severity,
      ruleId,
      offset < 0 ? 0 : offset,
      length < 0 ? 0 : length,
      messageKey,
      params: params,
      fix: fix,
    ));
  }

  void error(String ruleId, int offset, int length, String messageKey,
      {Map<String, String> params = const {}, DiagnosticFix? fix}) {
    add(DiagnosticSeverity.error, ruleId, offset, length, messageKey,
        params: params, fix: fix);
  }

  void warning(String ruleId, int offset, int length, String messageKey,
      {Map<String, String> params = const {}, DiagnosticFix? fix}) {
    add(DiagnosticSeverity.warning, ruleId, offset, length, messageKey,
        params: params, fix: fix);
  }

  void info(String ruleId, int offset, int length, String messageKey,
      {Map<String, String> params = const {}, DiagnosticFix? fix}) {
    add(DiagnosticSeverity.info, ruleId, offset, length, messageKey,
        params: params, fix: fix);
  }

  List<RawDiagnostic> takeAll() => List.unmodifiable(_items);
}
