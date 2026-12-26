import 'package:yaml/yaml.dart';

import 'raw_diagnostic.dart';

/// YAML scanner backed by the mature `package:yaml` parser.
///
/// Parsing errors are mapped onto stable rule ids and localization keys.
/// Additionally, tabs used for indentation are reported explicitly (YAML only
/// allows spaces for indentation) — but only when the document is not valid,
/// so valid block scalars that happen to contain tabs are never flagged.
void scanYaml(String source, RawDiagnosticSink sink) {
  var parsedOk = false;
  YamlException? parseError;
  try {
    loadYaml(source);
    parsedOk = true;
  } on YamlException catch (e) {
    parseError = e;
  } catch (e) {
    sink.error('yaml.syntax', 0, 0, 'diagnostics.yamlSyntax',
        params: {'message': _cleanMessage('$e')});
    return;
  }
  if (parsedOk) return;

  final error = parseError!;
  final message = error.message;
  final rawSpan = error.span;
  final offset = rawSpan?.start.offset ?? 0;
  final endOffset = rawSpan?.end.offset ?? offset;
  final length = (endOffset - offset).clamp(0, 1 << 20);

  final lower = message.toLowerCase();
  if (message.contains('Only expected one document')) {
    sink.error('yaml.multipleDocuments', offset, length,
        'diagnostics.yamlMultipleDocuments');
  } else if (lower.contains('duplicate mapping key') ||
      lower.contains('duplicate key')) {
    sink.error('yaml.duplicateKey', offset, length,
        'diagnostics.yamlDuplicateKey');
  } else if (lower.contains('undefined alias')) {
    sink.error('yaml.undefinedAlias', offset, length,
        'diagnostics.yamlUndefinedAlias');
  } else if (lower.contains('tab')) {
    sink.error('yaml.tabIndent', offset, length, 'diagnostics.yamlTabIndent');
    // The parser already points at the offending tab; don't duplicate it.
    return;
  } else {
    sink.error('yaml.syntax', offset, length, 'diagnostics.yamlSyntax',
        params: {'message': _cleanMessage(message)});
  }

  // Extra diagnostics for leading tabs when the parser did not mention a tab
  // itself (so the document is definitely invalid).
  _reportLeadingTabs(source, sink, errorOffset: offset);
}

String _cleanMessage(String message) {
  // Drop the trailing " at line X, column Y" the parser appends; the UI shows
  // the localized line/column separately.
  final cleaned = message.replaceAll(RegExp(r'\s+at line \d+, column \d+\.?$'), '');
  return cleaned.trim();
}

void _reportLeadingTabs(String source, RawDiagnosticSink sink,
    {required int errorOffset}) {
  var lineStart = 0;
  while (lineStart <= source.length) {
    var lineEnd = source.indexOf('\n', lineStart);
    if (lineEnd < 0) lineEnd = source.length;
    if (lineEnd - lineStart > 0 &&
        source.codeUnitAt(lineEnd - 1) == 0x0D) {
      lineEnd--;
    }
    var p = lineStart;
    var firstTab = -1;
    while (p < lineEnd) {
      final c = source.codeUnitAt(p);
      if (c == 0x20) {
        p++;
        continue;
      }
      if (c == 0x09) {
        if (firstTab < 0) firstTab = p;
        p++;
        continue;
      }
      break;
    }
    if (firstTab >= 0 && p < lineEnd) {
      final first = source.codeUnitAt(p);
      if (first != 0x23 /* # */) {
        // Avoid reporting the same location the parser already reported.
        final sameAsParser = (firstTab - errorOffset).abs() <= 1;
        if (!sameAsParser) {
          sink.error('yaml.tabIndent', firstTab, 1, 'diagnostics.yamlTabIndent');
        }
      }
    }
    if (lineEnd >= source.length) break;
    lineStart = lineEnd + 1;
  }
}
