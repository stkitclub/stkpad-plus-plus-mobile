import '../syntax/language_spec.dart';
import 'c_family_scanner.dart';
import 'css_scanner.dart';
import 'diagnostic.dart';
import 'js_scanner.dart';
import 'json_scanner.dart';
import 'markup_scanner.dart';
import 'python_scanner.dart';
import 'raw_diagnostic.dart';
import 'sql_scanner.dart';
import 'yaml_scanner.dart';

/// Result of analysing a document with [DiagnosticsEngine.analyze].
class DiagnosticsResult {
  /// Diagnostics sorted by position. Capped at [DiagnosticsEngine.maxDiagnostics].
  final List<Diagnostic> diagnostics;

  /// True when the scanner hit its diagnostic cap and dropped further issues.
  final bool truncated;

  /// True when the language has a diagnostics scanner.
  final bool supported;

  const DiagnosticsResult({
    required this.diagnostics,
    required this.truncated,
    required this.supported,
  });

  static const DiagnosticsResult empty = DiagnosticsResult(
    diagnostics: [],
    truncated: false,
    supported: false,
  );

  int get errorCount =>
      diagnostics.where((d) => d.severity == DiagnosticSeverity.error).length;

  int get warningCount =>
      diagnostics.where((d) => d.severity == DiagnosticSeverity.warning).length;

  int get infoCount =>
      diagnostics.where((d) => d.severity == DiagnosticSeverity.info).length;

  bool get hasErrors => errorCount > 0;

  bool get hasWarnings => warningCount > 0;

  bool get isEmpty => diagnostics.isEmpty;

  /// Human readable summary used in plain-text contexts/tests.
  String get summary {
    final parts = <String>[];
    if (errorCount > 0) parts.add('$errorCount error${errorCount == 1 ? '' : 's'}');
    if (warningCount > 0) parts.add('$warningCount warning${warningCount == 1 ? '' : 's'}');
    if (infoCount > 0) parts.add('$infoCount info');
    return parts.isEmpty ? '' : parts.join(' · ');
  }
}

/// Pure-Dart diagnostics facade shared by the desktop and Android apps.
///
/// Never throws: scanners are isolated and capped, and any unexpected failure
/// degrades to "no diagnostics" rather than risking the editor session.
class DiagnosticsEngine {
  DiagnosticsEngine._();

  /// Hard cap on diagnostics returned for one document.
  static const int maxDiagnostics = 200;

  /// Files larger than this many characters are analysed in a background
  /// isolate by the editor and show a partial (visible-window) result first.
  static const int largeFileThreshold = 120000;

  static const Set<CodeLanguage> _supported = {
    CodeLanguage.json,
    CodeLanguage.yaml,
    CodeLanguage.xml,
    CodeLanguage.html,
    CodeLanguage.javascript,
    CodeLanguage.typescript,
    CodeLanguage.python,
    CodeLanguage.c,
    CodeLanguage.cpp,
    CodeLanguage.csharp,
    CodeLanguage.java,
    CodeLanguage.php,
    CodeLanguage.css,
    CodeLanguage.sql,
  };

  static bool supports(CodeLanguage language) => _supported.contains(language);

  static DiagnosticsResult analyze(
    CodeLanguage language,
    String source, {
    bool jsonc = false,
    int limit = maxDiagnostics,
  }) {
    final effectiveLimit = limit < 1 ? 1 : limit;
    try {
      if (!supports(language) || source.isEmpty) {
        return DiagnosticsResult(
          diagnostics: const [],
          truncated: false,
          supported: supports(language),
        );
      }
      // Tolerate a leading UTF-8 BOM: scan the text after it and shift every
      // offset back by one so diagnostics still point into the original text.
      var text = source;
      var shift = 0;
      if (text.codeUnitAt(0) == 0xFEFF) {
        text = text.substring(1);
        shift = 1;
      }
      final sink = RawDiagnosticSink(effectiveLimit);
      switch (language) {
        case CodeLanguage.json:
          scanJson(text, sink, jsonc: jsonc);
          break;
        case CodeLanguage.yaml:
          scanYaml(text, sink);
          break;
        case CodeLanguage.xml:
          scanXml(text, sink);
          break;
        case CodeLanguage.html:
          scanHtml(text, sink);
          break;
        case CodeLanguage.javascript:
        case CodeLanguage.typescript:
          scanJs(text, sink);
          break;
        case CodeLanguage.python:
          scanPython(text, sink);
          break;
        case CodeLanguage.c:
        case CodeLanguage.cpp:
        case CodeLanguage.csharp:
        case CodeLanguage.java:
        case CodeLanguage.php:
          scanCFamily(text, sink, language);
          break;
        case CodeLanguage.css:
          scanCss(text, sink);
          break;
        case CodeLanguage.sql:
          scanSql(text, sink);
          break;
        default:
          break;
      }
      return _finalize(source, sink, effectiveLimit,
          supported: true, shift: shift);
    } catch (_) {
      // Defensive: diagnostics must never crash the editor.
      return DiagnosticsResult(
        diagnostics: const [],
        truncated: false,
        supported: supports(language),
      );
    }
  }

  static DiagnosticsResult _finalize(
    String source,
    RawDiagnosticSink sink,
    int limit, {
    required bool supported,
    int shift = 0,
  }) {
    final lineStarts = _lineStarts(source);
    final seen = <String>{};
    final items = <Diagnostic>[];
    for (final raw in sink.takeAll()) {
      final offset = (raw.offset + shift).clamp(0, source.length);
      final length = raw.length.clamp(0, source.length - offset);
      final key = '${raw.ruleId}@$offset#${raw.messageKey}';
      if (!seen.add(key)) continue;
      final loc = _locate(lineStarts, offset);
      items.add(Diagnostic(
        severity: raw.severity,
        ruleId: raw.ruleId,
        offset: offset,
        length: length,
        line: loc.$1,
        column: loc.$2,
        messageKey: raw.messageKey,
        params: raw.params,
        fix: raw.fix,
      ));
    }
    items.sort((a, b) {
      final byOffset = a.offset.compareTo(b.offset);
      if (byOffset != 0) return byOffset;
      final bySeverity = a.severity.index.compareTo(b.severity.index);
      if (bySeverity != 0) return bySeverity;
      return a.ruleId.compareTo(b.ruleId);
    });
    final truncated = sink.truncated || items.length > limit;
    final capped = items.length > limit ? items.sublist(0, limit) : items;
    return DiagnosticsResult(
      diagnostics: List.unmodifiable(capped),
      truncated: truncated,
      supported: supported,
    );
  }

  static List<int> _lineStarts(String source) {
    final starts = <int>[0];
    for (var i = 0; i < source.length; i++) {
      if (source.codeUnitAt(i) == 0x0A) starts.add(i + 1);
    }
    return starts;
  }

  /// Returns (line, column), both 1-based, for a character [offset].
  static (int, int) _locate(List<int> starts, int offset) {
    var lo = 0;
    var hi = starts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (starts[mid] <= offset) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return (lo + 1, offset - starts[lo] + 1);
  }

  /// Converts a character offset of [source] into a 1-based line/column.
  static (int, int) lineColumnAt(String source, int offset) {
    final clamped = offset.clamp(0, source.length);
    return _locate(_lineStarts(source), clamped);
  }
}
