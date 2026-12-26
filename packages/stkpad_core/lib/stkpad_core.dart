/// STKPad++ shared pure-Dart core.
///
/// Used by both the Windows/desktop edition and the Android edition so the
/// editor behaviour, formatting, encodings and diagnostics stay identical.
library;

export 'diagnostics/diagnostic.dart';
export 'diagnostics/diagnostics_engine.dart';
export 'diff/line_diff.dart';
export 'editing/editing_ops.dart';
export 'encoding/text_encodings.dart';
export 'formatters/code_formatters.dart';
export 'syntax/language_spec.dart';
export 'syntax/syntax_tokenizer.dart';
export 'tools/path_utils.dart';
export 'tools/search_replacer.dart';