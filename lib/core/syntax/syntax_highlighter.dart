import 'package:material_ui/material_ui.dart';
import '../theme/app_themes.dart';
import 'language_spec.dart';
import 'syntax_tokenizer.dart';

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

/// Custom TextEditingController providing fast, token-based syntax
/// highlighting, bracket pair matching, and live active search match
/// highlighting.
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

  // Token cache so cursor moves / selection changes do not retokenize.
  String? _cachedSource;
  CodeLanguage? _cachedLanguage;
  List<SyntaxToken> _cachedTokens = const [];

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

  List<SyntaxToken> _tokensFor(CodeLanguage lang, String source) {
    if (_cachedLanguage == lang && _cachedSource == source) {
      return _cachedTokens;
    }
    final tokens = tokenizeSyntax(lang, source);
    _cachedLanguage = lang;
    _cachedSource = source;
    _cachedTokens = tokens;
    return tokens;
  }

  TextStyle _styleFor(
    SyntaxTokenKind kind,
    TextStyle base,
    CodeSyntaxPalette palette,
  ) {
    switch (kind) {
      case SyntaxTokenKind.plain:
        return base.copyWith(color: palette.plainText);
      case SyntaxTokenKind.comment:
        return base.copyWith(
          color: palette.comment,
          fontStyle: FontStyle.italic,
        );
      case SyntaxTokenKind.keyword:
        return base.copyWith(
          color: palette.keyword,
          fontWeight: FontWeight.w600,
        );
      case SyntaxTokenKind.heading:
        return base.copyWith(
          color: palette.keyword,
          fontWeight: FontWeight.w700,
        );
      case SyntaxTokenKind.string:
        return base.copyWith(color: palette.string);
      case SyntaxTokenKind.number:
        return base.copyWith(color: palette.number);
      case SyntaxTokenKind.typeName:
      case SyntaxTokenKind.key:
      case SyntaxTokenKind.variable:
        return base.copyWith(color: palette.typeName);
      case SyntaxTokenKind.bold:
        return base.copyWith(
          color: palette.typeName,
          fontWeight: FontWeight.w600,
        );
      case SyntaxTokenKind.functionName:
      case SyntaxTokenKind.attribute:
        return base.copyWith(color: palette.functionName);
      case SyntaxTokenKind.link:
        return base.copyWith(
          color: palette.functionName,
          decoration: TextDecoration.underline,
        );
      case SyntaxTokenKind.operator:
        return base.copyWith(color: palette.operator);
      case SyntaxTokenKind.tag:
        return base.copyWith(
          color: palette.keyword,
          fontWeight: FontWeight.w600,
        );
    }
  }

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

  Set<int> _findBracketMatchIndices(List<SyntaxToken> tokens) {
    final sel = value.selection;
    if (!sel.isValid || !sel.isCollapsed || text.isEmpty) return const {};
    final pos = sel.baseOffset;

    // Only brackets tokenized as operators count: brackets inside comments or
    // strings never participate in matching.
    final brackets = <({int pos, String ch})>[];
    for (final token in tokens) {
      if (token.kind != SyntaxTokenKind.operator) continue;
      for (var i = token.start; i < token.end; i++) {
        final ch = text[i];
        if (_openToClose.containsKey(ch) || _closeToOpen.containsKey(ch)) {
          brackets.add((pos: i, ch: ch));
        }
      }
    }
    if (brackets.isEmpty) return const {};

    int? probeIndex;
    for (var i = 0; i < brackets.length; i++) {
      if (brackets[i].pos == pos) {
        probeIndex = i;
        break;
      }
    }
    if (probeIndex == null) {
      for (var i = 0; i < brackets.length; i++) {
        if (brackets[i].pos == pos - 1) {
          probeIndex = i;
          break;
        }
      }
    }
    if (probeIndex == null) return const {};
    final probe = brackets[probeIndex];
    final ch = probe.ch;

    if (_openToClose.containsKey(ch)) {
      final target = _openToClose[ch]!;
      var depth = 0;
      for (var i = probeIndex; i < brackets.length; i++) {
        final b = brackets[i];
        if (b.ch == ch) depth++;
        if (b.ch == target) depth--;
        if (depth == 0) return {probe.pos, b.pos};
      }
    } else if (_closeToOpen.containsKey(ch)) {
      final target = _closeToOpen[ch]!;
      var depth = 0;
      for (var i = probeIndex; i >= 0; i--) {
        final b = brackets[i];
        if (b.ch == ch) depth++;
        if (b.ch == target) depth--;
        if (depth == 0) return {b.pos, probe.pos};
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
      final re =
          RegExp(pattern, caseSensitive: searchCaseSensitive, multiLine: true);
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
    final palette =
        syntaxPalette ?? Theme.of(context).extension<CodeSyntaxPalette>();
    final baseStyle = style ?? const TextStyle(fontFamily: 'monospace');

    if (palette == null ||
        (language == CodeLanguage.plainText && !hasSearchHighlight)) {
      return TextSpan(text: text, style: baseStyle);
    }

    // Large files keep full highlighting around the caret instead of dropping
    // colors altogether: tokenize a line-aligned window around the selection
    // and render the rest as plain text. This bounds span count while typing.
    var windowStart = 0;
    var windowEnd = text.length;
    if (text.length > 120000) {
      const radius = 60000;
      final sel = value.selection;
      final center =
          (sel.isValid ? sel.baseOffset : 0).clamp(0, text.length);
      windowStart = center - radius;
      if (windowStart <= 0) {
        windowStart = 0;
      } else {
        final nl = text.lastIndexOf('\n', windowStart);
        windowStart = nl == -1 ? 0 : nl + 1;
      }
      windowEnd = center + radius;
      if (windowEnd >= text.length) {
        windowEnd = text.length;
      } else {
        final nl = text.indexOf('\n', windowEnd);
        windowEnd = nl == -1 ? text.length : nl;
      }
    }

    final windowText = text.substring(windowStart, windowEnd);
    final tokens = _tokensFor(language, windowText);
    final matchIndices = _findBracketMatchIndices(tokens)
        .map((i) => i + windowStart)
        .toSet();

    final plainStyle = baseStyle.copyWith(color: palette.plainText);
    var currentSpans = <TextSpan>[
      if (windowStart > 0)
        TextSpan(text: text.substring(0, windowStart), style: plainStyle),
      for (final token in tokens)
        if (token.end > token.start)
          TextSpan(
            text: token.textIn(windowText),
            style: _styleFor(token.kind, baseStyle, palette),
          ),
      if (windowEnd < text.length)
        TextSpan(text: text.substring(windowEnd), style: plainStyle),
    ];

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
          result.add(
            TextSpan(
              text: chunk.substring(local, relStart),
              style: span.style,
            ),
          );
        }
        // Skip the overlapping prefix when a search match and a bracket
        // highlight land on the same character.
        final from = relStart < local ? local : relStart;
        if (relEnd <= from) continue;
        result.add(TextSpan(
          text: chunk.substring(from, relEnd),
          style: (span.style ?? const TextStyle()).copyWith(
            backgroundColor: backgroundColor,
            fontWeight: fontWeight,
          ),
        ));
        local = relEnd;
      }
      if (local < chunk.length) {
        result.add(
          TextSpan(text: chunk.substring(local), style: span.style),
        );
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
