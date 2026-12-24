import 'package:material_ui/material_ui.dart';
import '../theme/app_themes.dart';
import 'language_spec.dart';

/// Whether a `//`, `#` or `--` token is a real line comment in [language].
/// CSS `#hex` is not a comment, C/C++ `#include` is a preprocessor directive,
/// Markdown `#` is a heading only at the start of a line.
bool isLineCommentToken(
  CodeLanguage language,
  String token, {
  required bool atLineStart,
}) {
  if (token.startsWith('//')) {
    return language == CodeLanguage.javascript ||
        language == CodeLanguage.typescript ||
        language == CodeLanguage.c ||
        language == CodeLanguage.cpp ||
        language == CodeLanguage.java ||
        language == CodeLanguage.csharp ||
        language == CodeLanguage.php;
  }
  if (token.startsWith('#')) {
    if (language == CodeLanguage.markdown) return atLineStart;
    return language.usesHashLineComment;
  }
  if (token.startsWith('--')) return language == CodeLanguage.sql;
  return false;
}

/// Whether a `/* ... */` or `<!-- ... -->` token is a real block comment.
bool isBlockCommentToken(CodeLanguage language, String token) {
  if (token.startsWith('<!--')) return language.usesHtmlComments;
  if (token.startsWith('/*')) return language.usesSlashBlockComment;
  return false;
}

/// Custom TextEditingController providing fast, regex-driven syntax highlighting,
/// bracket pair matching, and live active search match highlighting.
class SyntaxHighlightingController extends TextEditingController {
  SyntaxHighlightingController({
    super.text,
    this.language = CodeLanguage.plainText,
    this.syntaxPalette,
    this.searchHighlight,
    this.searchCaseSensitive = false,
    this.searchRegex = false,
    this.searchWholeWord = false,
  });

  CodeLanguage language;
  CodeSyntaxPalette? syntaxPalette;
  String? searchHighlight;
  bool searchCaseSensitive;
  bool searchRegex;
  bool searchWholeWord;

  bool get hasSearchHighlight =>
      searchHighlight != null && searchHighlight!.isNotEmpty;

  void setSearchHighlight({
    String? query,
    bool caseSensitive = false,
    bool regex = false,
    bool wholeWord = false,
  }) {
    searchHighlight = query;
    searchCaseSensitive = caseSensitive;
    searchRegex = regex;
    searchWholeWord = wholeWord;
    notifyListeners();
  }

  void clearSearchHighlight() {
    if (searchHighlight == null || searchHighlight!.isEmpty) return;
    searchHighlight = null;
    notifyListeners();
  }

  static final RegExp _tokenMaster = RegExp(
    r'(?<blockComment>/\*[\s\S]*?\*/|<!--[\s\S]*?-->)|'
    r'(?<lineComment>//[^\n]*|#[^\n]*|--[^\n]*)|'
    r'(?<string>"(?:\\.|[^"\\])*"|' "'" r"(?:\\.|[^'\\])*'" r'|`(?:\\.|[^`\\])*`)|'
    r'(?<tag></?[A-Za-z][A-Za-z0-9\-]*)|'
    r'(?<number>\b0x[0-9a-fA-F]+\b|\b\d+(?:\.\d+)?\b)|'
    r'(?<word>\b[A-Za-z_][A-Za-z0-9_]*\b)',
    multiLine: true,
  );

  static const Map<String, String> _openToClose = {
    '(': ')',
    '[': ']',
    '{': '}',
    '<': '>',
  };
  static const Map<String, String> _closeToOpen = {
    ')': '(',
    ']': '[',
    '}': '{',
    '>': '<',
  };

  static bool _isAtLineStart(String source, int index) {
    for (var i = index - 1; i >= 0; i--) {
      final ch = source[i];
      if (ch == '\n') return true;
      if (ch != ' ' && ch != '\t') return false;
    }
    return true;
  }

  Set<int> _findBracketMatchIndices() {
    final sel = value.selection;
    if (!sel.isValid || !sel.isCollapsed || text.isEmpty) return const {};
    final pos = sel.baseOffset;

    int? probe;
    if (pos < text.length &&
        (_openToClose.containsKey(text[pos]) ||
            _closeToOpen.containsKey(text[pos]))) {
      probe = pos;
    } else if (pos > 0 &&
        (_openToClose.containsKey(text[pos - 1]) ||
            _closeToOpen.containsKey(text[pos - 1]))) {
      probe = pos - 1;
    }
    if (probe == null) return const {};

    final ch = text[probe];
    if (_openToClose.containsKey(ch)) {
      final target = _openToClose[ch]!;
      var depth = 0;
      for (var i = probe; i < text.length; i++) {
        if (text[i] == ch) depth++;
        if (text[i] == target) depth--;
        if (depth == 0) return {probe, i};
      }
    } else if (_closeToOpen.containsKey(ch)) {
      final target = _closeToOpen[ch]!;
      var depth = 0;
      for (var i = probe; i >= 0; i--) {
        if (text[i] == ch) depth++;
        if (text[i] == target) depth--;
        if (depth == 0) return {i, probe};
      }
    }
    return const {};
  }

  List<_Range> _findSearchRanges() {
    final query = searchHighlight;
    if (query == null || query.isEmpty) return const [];
    var pattern = searchRegex ? query : RegExp.escape(query);
    if (searchWholeWord) {
      pattern = r'\b' + pattern + r'\b';
    }
    try {
      final re = RegExp(pattern, caseSensitive: searchCaseSensitive, multiLine: true);
      final out = <_Range>[];
      for (final m in re.allMatches(text)) {
        if (m.end > m.start) {
          out.add(_Range(m.start, m.end));
          if (out.length > 400) break; // keep UI crisp
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final palette = syntaxPalette ?? Theme.of(context).extension<CodeSyntaxPalette>();
    final baseStyle = style ?? const TextStyle(fontFamily: 'monospace');

    if (palette == null ||
        (language == CodeLanguage.plainText && !hasSearchHighlight)) {
      return TextSpan(text: text, style: baseStyle);
    }

    if (text.length > 120000) {
      return TextSpan(text: text, style: baseStyle.copyWith(color: palette.plainText));
    }

    final keywords = LanguageKeywords.forLanguage(language);
    final matchIndices = _findBracketMatchIndices();
    final spans = <TextSpan>[];
    var cursor = 0;

    if (language != CodeLanguage.plainText) {
      for (final match in _tokenMaster.allMatches(text)) {
        if (match.start > cursor) {
          spans.add(TextSpan(
            text: text.substring(cursor, match.start),
            style: baseStyle.copyWith(color: palette.plainText),
          ));
        }

        final tokenText = match.group(0)!;
        TextStyle tokenStyle = baseStyle.copyWith(color: palette.plainText);

        if (match.namedGroup('blockComment') != null) {
          if (isBlockCommentToken(language, tokenText)) {
            tokenStyle = baseStyle.copyWith(
              color: palette.comment,
              fontStyle: FontStyle.italic,
            );
          }
        } else if (match.namedGroup('lineComment') != null) {
          final atLineStart = _isAtLineStart(text, match.start);
          if (isLineCommentToken(language, tokenText, atLineStart: atLineStart)) {
            if (language == CodeLanguage.markdown) {
              tokenStyle = baseStyle.copyWith(
                color: palette.keyword,
                fontWeight: FontWeight.w700,
              );
            } else {
              tokenStyle = baseStyle.copyWith(
                color: palette.comment,
                fontStyle: FontStyle.italic,
              );
            }
          } else if (tokenText.startsWith('#') &&
              (language == CodeLanguage.c || language == CodeLanguage.cpp)) {
            // Preprocessor directives are not comments; highlight as keywords.
            tokenStyle = baseStyle.copyWith(
              color: palette.keyword,
              fontWeight: FontWeight.w600,
            );
          }
        } else if (match.namedGroup('string') != null) {
          tokenStyle = baseStyle.copyWith(color: palette.string);
        } else if (match.namedGroup('tag') != null &&
            (language == CodeLanguage.html ||
                language == CodeLanguage.xml ||
                language == CodeLanguage.markdown ||
                language == CodeLanguage.javascript ||
                language == CodeLanguage.typescript)) {
          tokenStyle = baseStyle.copyWith(
            color: palette.keyword,
            fontWeight: FontWeight.w600,
          );
        } else if (match.namedGroup('number') != null) {
          tokenStyle = baseStyle.copyWith(color: palette.number);
        } else if (match.namedGroup('word') != null) {
          final word = tokenText;
          if (language == CodeLanguage.sql && keywords.contains(word.toUpperCase())) {
            tokenStyle = baseStyle.copyWith(
              color: palette.keyword,
              fontWeight: FontWeight.w600,
            );
          } else if (keywords.contains(word)) {
            tokenStyle = baseStyle.copyWith(
              color: palette.keyword,
              fontWeight: FontWeight.w600,
            );
          } else if (language == CodeLanguage.json || language == CodeLanguage.yaml) {
            final after = match.end < text.length ? text[match.end] : '';
            if (after == ':') {
              tokenStyle = baseStyle.copyWith(color: palette.typeName);
            }
          } else if (match.end < text.length && text[match.end] == '(') {
            tokenStyle = baseStyle.copyWith(color: palette.functionName);
          } else if (word.isNotEmpty &&
              word[0].toUpperCase() == word[0] &&
              word[0].toLowerCase() != word[0] &&
              word.length > 1) {
            tokenStyle = baseStyle.copyWith(color: palette.typeName);
          }
        }

        spans.add(TextSpan(text: tokenText, style: tokenStyle));
        cursor = match.end;
      }
    }

    if (cursor < text.length) {
      spans.add(TextSpan(
        text: text.substring(cursor),
        style: baseStyle.copyWith(color: palette.plainText),
      ));
    }

    var currentSpans = spans;

    // 1. Live search match highlights
    final searchRanges = _findSearchRanges();
    if (searchRanges.isNotEmpty) {
      currentSpans = _overlayRangesList(
        currentSpans,
        searchRanges,
        backgroundColor: palette.searchHighlight,
      );
    }

    // 2. Bracket-match highlight overlay
    if (matchIndices.isNotEmpty) {
      currentSpans = _overlayRangesList(
        currentSpans,
        matchIndices.map((i) => _Range(i, i + 1)).toList(),
        backgroundColor: palette.bracketMatch.withValues(alpha: 0.45),
        fontWeight: FontWeight.w800,
      );
    }

    return TextSpan(children: currentSpans, style: baseStyle);
  }

  List<TextSpan> _overlayRangesList(
    List<TextSpan> source,
    List<_Range> ranges, {
    required Color backgroundColor,
    FontWeight? fontWeight,
  }) {
    final sorted = List<_Range>.from(ranges)
      ..sort((a, b) => a.start.compareTo(b.start));
    final result = <TextSpan>[];
    var pos = 0;

    for (final span in source) {
      final chunk = span.text ?? '';
      final start = pos;
      final end = pos + chunk.length;
      var local = 0;

      for (final r in sorted) {
        if (r.end <= start || r.start >= end) continue;
        final relStart = (r.start - start).clamp(0, chunk.length);
        final relEnd = (r.end - start).clamp(0, chunk.length);
        if (relStart > local) {
          result.add(TextSpan(text: chunk.substring(local, relStart), style: span.style));
        }
        result.add(TextSpan(
          text: chunk.substring(relStart, relEnd),
          style: (span.style ?? const TextStyle()).copyWith(
            backgroundColor: backgroundColor,
            fontWeight: fontWeight,
          ),
        ));
        local = relEnd;
      }
      if (local < chunk.length) {
        result.add(TextSpan(text: chunk.substring(local), style: span.style));
      }
      pos = end;
    }

    return result;
  }
}

class _Range {
  const _Range(this.start, this.end);
  final int start;
  final int end;
}
