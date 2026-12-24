import 'language_spec.dart';

/// Semantic categories produced by the syntax tokenizer.
enum SyntaxTokenKind {
  plain,
  comment,
  keyword,
  string,
  number,
  typeName,
  functionName,
  operator,
  tag,
  attribute,
  key,
  variable,
  heading,
  bold,
  link,
}

/// A contiguous slice of source text attributed to a [SyntaxTokenKind].
class SyntaxToken {
  const SyntaxToken(this.start, this.end, this.kind);

  final int start;
  final int end;
  final SyntaxTokenKind kind;

  int get length => end - start;

  String textIn(String source) => source.substring(start, end);

  @override
  String toString() => 'SyntaxToken($start..$end, ${kind.name})';
}

/// Tokenizes [source] for [language].
///
/// The returned tokens always cover the whole source contiguously, including
/// plain runs between interesting tokens. Comment markers inside strings are
/// never treated as comments because strings are matched in the same lexer.
List<SyntaxToken> tokenizeSyntax(CodeLanguage language, String source) {
  if (source.isEmpty) return const [];
  if (language == CodeLanguage.plainText) {
    return [SyntaxToken(0, source.length, SyntaxTokenKind.plain)];
  }
  final pattern = _lexerFor(language);
  final state = _LexState();
  final out = <SyntaxToken>[];
  var cursor = 0;

  for (final match in pattern.allMatches(source)) {
    if (match.start < cursor) continue;
    if (match.start > cursor) {
      out.add(SyntaxToken(cursor, match.start, SyntaxTokenKind.plain));
    }
    out.addAll(_classify(language, source, match, state));
    cursor = match.end;
  }
  if (cursor < source.length) {
    out.add(SyntaxToken(cursor, source.length, SyntaxTokenKind.plain));
  }
  return out;
}

final Map<CodeLanguage, RegExp> _lexerCache = {};

RegExp _lexerFor(CodeLanguage language) =>
    _lexerCache.putIfAbsent(language, () => _buildLexer(language));

const String _letters = 'A-Za-z';
const String _numLiteral = r'(?:0[xX][0-9a-fA-F_]+|0[bB][01_]+|0[oO][0-7_]+|\d[\d_]*(?:\.[\d_]+)?(?:[eE][+-]?\d+)?|\.\d[\d_]*(?:[eE][+-]?\d+)?)(?:[fFdDlLuUjJn]+)?';
const String _stringBody = r'''(?:"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`)''';

RegExp _buildLexer(CodeLanguage language) {
  final parts = <String>[];
  void add(String name, String pattern) => parts.add('(?<$name>$pattern)');

  // 1) Block comments (language-specific families only).
  final blockComments = <String>[
    if (language.usesSlashBlockComment) r'/\*[\s\S]*?\*/',
    if (language.usesHtmlComments) r'<!--[\s\S]*?-->',
  ];
  if (blockComments.isNotEmpty) add('blockComment', blockComments.join('|'));

  // 2) PHP tags / attributes.
  if (language == CodeLanguage.php) {
    add('phpAttribute', r'#\[[^\]\n]*\]');
    add('phpTag', r'<\?(?:php\b|=)?|\?>');
  }

  // 3) C/C++ preprocessor include with header path split into two tokens.
  if (language == CodeLanguage.c || language == CodeLanguage.cpp) {
    add('includeLine', r'^[ \t]*#[ \t]*(?:include|import)[ \t]*[<"][^>"\n]*[>"]');
  }
  if (language == CodeLanguage.c ||
      language == CodeLanguage.cpp ||
      language == CodeLanguage.csharp) {
    add('preproc', r'^[ \t]*#[ \t]*[A-Za-z_][A-Za-z0-9_]*');
  }

  // 4) Markup / Markdown constructs.
  if (language == CodeLanguage.html || language == CodeLanguage.xml) {
    add('doctype', r'<!DOCTYPE[^>]*>|<!doctype[^>]*>');
  }
  if (language == CodeLanguage.markdown) {
    add('mdFence', r'^[ \t]*```[^\n]*');
    add('mdHeading', r'^[ \t]{0,3}#{1,6}(?:[ \t][^\n]*)?');
    add('mdHr', r'^[ \t]*(?:-{3,}|\*{3,}|_{3,})[ \t]*$');
    add('mdQuote', r'^[ \t]*>[^\n]*');
    add('mdList', r'^[ \t]*(?:[-*+]|\d{1,3}\.)[ \t]+');
    add('mdBold', r'\*\*[^\n]+?\*\*|__[^\n]+?__');
    add('mdLink', r'!?\[[^\]\n]*\]\([^)\n]*\)');
  }

  // 5) Line comments (language-specific markers; # in YAML/Bash only at a
  //    word boundary so URLs and ${var#pattern} stay intact).
  final lineComments = <String>[];
  if (language == CodeLanguage.javascript ||
      language == CodeLanguage.typescript ||
      language == CodeLanguage.c ||
      language == CodeLanguage.cpp ||
      language == CodeLanguage.java ||
      language == CodeLanguage.csharp ||
      language == CodeLanguage.php) {
    lineComments.add(r'//[^\n]*');
  }
  if (language == CodeLanguage.php) {
    lineComments.add(r'#[^\n]*');
  }
  if (language == CodeLanguage.python) {
    lineComments.add(r'#[^\n]*');
  }
  if (language == CodeLanguage.yaml) {
    lineComments.add(r'(?:^|(?<=[ \t]))#[^\n]*');
  }
  if (language == CodeLanguage.bash) {
    lineComments.add(r'(?:^|(?<=[ \t;&|()]))#[^\n]*');
  }
  if (language == CodeLanguage.sql) {
    lineComments.add(r'--[^\n]*');
  }
  if (lineComments.isNotEmpty) add('lineComment', lineComments.join('|'));

  // 6) Decorators / annotations / CSS at-rules.
  if (language == CodeLanguage.python ||
      language == CodeLanguage.java ||
      language == CodeLanguage.javascript ||
      language == CodeLanguage.typescript) {
    add('decorator', r'@[A-Za-z_][A-Za-z0-9_.]*');
  }
  if (language == CodeLanguage.css) {
    add('decorator', r'@[A-Za-z-]+');
  }

  // 7) Triple-quoted strings (Python docs / multi-line literals).
  if (language == CodeLanguage.python) {
    add(
      'tripleString',
      r'''(?:\b[rRbBfFuU]{1,2})?(?:"{3}[\s\S]*?"{3}|'{3}[\s\S]*?'{3})''',
    );
  }

  // 8) Strings (with common prefixes: r/b/f/u, L/u8, @"..."/$"...").
  if (language == CodeLanguage.markdown) {
    add('string', r'`[^`\n]+`');
  } else {
    add(
      'string',
      '(?:\\b(?:[uU]8|[\$@]{1,2}|[$_letters]{1,2}))?$_stringBody',
    );
  }

  // 9) HTML entities.
  if (language == CodeLanguage.html ||
      language == CodeLanguage.xml ||
      language == CodeLanguage.markdown) {
    add(
      'entity',
      r'&[A-Za-z][A-Za-z0-9]*;|&#\d+;|&#[xX][0-9a-fA-F]+;',
    );
  }

  // 10) Markup tags (HTML/XML/JSX/Markdown).
  if (language == CodeLanguage.html ||
      language == CodeLanguage.xml ||
      language == CodeLanguage.javascript ||
      language == CodeLanguage.typescript ||
      language == CodeLanguage.markdown) {
    add('tag', r'</?[A-Za-z][A-Za-z0-9:._-]*|</?>');
  }

  // 11) CSS hex colors (before numbers/operators).
  if (language == CodeLanguage.css) {
    add('cssHex', r'#[0-9a-fA-F]{3,8}\b');
  }

  // 12) PHP / Bash variables.
  if (language == CodeLanguage.php) {
    add('variable', r'\$[A-Za-z_][A-Za-z0-9_]*');
  }
  if (language == CodeLanguage.bash) {
    add(
      'variable',
      r'\$\{[^}\n]+\}|\$[A-Za-z_][A-Za-z0-9_]*|\$[0-9@#?$!*-]',
    );
  }

  // 13) Numbers (hex/bin/oct/float/exponent/separators/suffixes).
  add('number', _numLiteral);

  // 14) Identifiers / keywords.
  add('word', r'[A-Za-z_$][A-Za-z0-9_$]*');

  // 15) Operators and punctuation.
  add(
    'operator',
    r'>>>=|===|!==|>>>|<<=|>>=|\.\.\.|=>|->|::|\?\?=?|\?\.|\+\+|--|\+=|-=|\*=|/=|%=|&=|\|=|\^=|==|!=|<=|>=|&&|\|\||<<|>>|\*\*|[+\-*/%=&|^~!<>?:.()\[\]{},;]',
  );

  return RegExp(parts.join('|'), multiLine: true);
}

class _LexState {
  String? lastSignificant;
  SyntaxTokenKind? lastKind;
  bool expectType = false;
  bool expectFunction = false;
  bool cssInBlock = false;
  bool inTag = false;
}

const Set<String> _typeDeclKeywords = {
  'class',
  'struct',
  'interface',
  'enum',
  'trait',
  'record',
  'namespace',
  'type',
  'extends',
  'implements',
  'new',
};

const Set<String> _functionDeclKeywords = {'def', 'function', 'fn'};

const Set<String> _jsonLiterals = {'true', 'false', 'null'};
const Set<String> _yamlLiterals = {
  'true',
  'false',
  'null',
  'yes',
  'no',
  'on',
  'off',
};

const Set<String> _cssUnits = {
  'px', 'em', 'rem', 'vh', 'vw', 'vmin', 'vmax', 'pt', 'pc', 'cm', 'mm',
  'in', 'ex', 'ch', 'fr', 'deg', 'rad', 'grad', 'turn', 's', 'ms', 'hz',
  'khz', 'dpi', 'dpcm', 'dppx',
};

void _resetExpectations(_LexState state) {
  state.expectType = false;
  state.expectFunction = false;
}

List<SyntaxToken> _classify(
  CodeLanguage language,
  String source,
  RegExpMatch match,
  _LexState state,
) {
  String? group;
  for (final name in match.groupNames) {
    if (match.namedGroup(name) != null) {
      group = name;
      break;
    }
  }
  final text = match.group(0)!;
  final range = SyntaxToken(match.start, match.end, SyntaxTokenKind.plain);
  if (group == null) return [range];

  switch (group) {
    case 'blockComment':
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.comment)];
    case 'includeLine':
      return _splitIncludeLine(source, match, text);
    case 'preproc':
      _resetExpectations(state);
      final directive = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (directive.startsWith('#define') || directive.startsWith('#undef')) {
        state.expectType = true;
      }
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.keyword;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.keyword)];
    case 'phpAttribute':
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.typeName;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.typeName)];
    case 'phpTag':
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.keyword;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.keyword)];
    case 'doctype':
    case 'mdFence':
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.keyword;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.keyword)];
    case 'mdHeading':
      state.lastSignificant = null;
      state.lastKind = SyntaxTokenKind.heading;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.heading)];
    case 'mdHr':
    case 'mdList':
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.operator;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.operator)];
    case 'mdQuote':
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.comment)];
    case 'mdBold':
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.bold)];
    case 'mdLink':
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.link)];
    case 'lineComment':
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.comment)];
    case 'decorator':
      _resetExpectations(state);
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.typeName;
      return [
        SyntaxToken(
          match.start,
          match.end,
          language == CodeLanguage.css
              ? SyntaxTokenKind.keyword
              : SyntaxTokenKind.typeName,
        ),
      ];
    case 'tripleString':
      _resetExpectations(state);
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.string;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.string)];
    case 'string':
      _resetExpectations(state);
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.string;
      if (language == CodeLanguage.sql && text.startsWith('"')) {
        return [SyntaxToken(match.start, match.end, SyntaxTokenKind.typeName)];
      }
      if ((language == CodeLanguage.json || language == CodeLanguage.yaml) &&
          _nextNonSpaceChar(source, match.end) == ':') {
        return [SyntaxToken(match.start, match.end, SyntaxTokenKind.key)];
      }
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.string)];
    case 'entity':
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.typeName;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.typeName)];
    case 'tag':
      if ((language == CodeLanguage.javascript ||
              language == CodeLanguage.typescript) &&
          !_looksLikeJsxTag(source, match.start, text)) {
        // `a<b` or `Array<string>` is a comparison/generic, not a JSX tag.
        final openLen = text.startsWith('</') ? 2 : 1;
        final out = <SyntaxToken>[
          SyntaxToken(match.start, match.start + openLen, SyntaxTokenKind.operator),
        ];
        if (match.start + openLen < match.end) {
          out.add(
            _classifyWord(
              language,
              source,
              match.start + openLen,
              match.end,
              source.substring(match.start + openLen, match.end),
              state,
            ),
          );
        } else {
          state.lastSignificant = text;
          state.lastKind = SyntaxTokenKind.operator;
        }
        return out;
      }
      _resetExpectations(state);
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.tag;
      if (language == CodeLanguage.html ||
          language == CodeLanguage.xml ||
          language == CodeLanguage.javascript ||
          language == CodeLanguage.typescript) {
        state.inTag = !text.startsWith('</');
      }
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.tag)];
    case 'cssHex':
      _resetExpectations(state);
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.number;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.number)];
    case 'variable':
      _resetExpectations(state);
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.variable;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.variable)];
    case 'number':
      _resetExpectations(state);
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.number;
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.number)];
    case 'operator':
      _resetExpectations(state);
      state.lastSignificant = text;
      state.lastKind = SyntaxTokenKind.operator;
      if (text == '{') {
        state.cssInBlock = true;
      } else if (text == '}') {
        state.cssInBlock = false;
      } else if (text == '>' || text == '<') {
        state.inTag = false;
      }
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.operator)];
    case 'word':
      return [_classifyWord(language, source, match.start, match.end, text, state)];
    default:
      return [range];
  }
}

List<SyntaxToken> _splitIncludeLine(
  String source,
  RegExpMatch match,
  String text,
) {
  final out = <SyntaxToken>[];
  final hash = text.indexOf('#');
  final hashPos = match.start + (hash < 0 ? 0 : hash);
  if (hashPos > match.start) {
    out.add(SyntaxToken(match.start, hashPos, SyntaxTokenKind.plain));
  }
  final directive = RegExp(r'#[ \t]*(?:include|import)').firstMatch(text);
  if (directive == null) {
    out.add(SyntaxToken(hashPos, match.end, SyntaxTokenKind.keyword));
    return out;
  }
  final dirStart = match.start + directive.start;
  final dirEnd = match.start + directive.end;
  if (dirStart > hashPos) {
    out.add(SyntaxToken(hashPos, dirStart, SyntaxTokenKind.plain));
  }
  out.add(SyntaxToken(dirStart, dirEnd, SyntaxTokenKind.keyword));
  var headerStart = dirEnd;
  while (headerStart < match.end &&
      (source[headerStart] == ' ' || source[headerStart] == '\t')) {
    headerStart++;
  }
  if (headerStart > dirEnd) {
    out.add(SyntaxToken(dirEnd, headerStart, SyntaxTokenKind.plain));
  }
  if (headerStart < match.end) {
    out.add(SyntaxToken(headerStart, match.end, SyntaxTokenKind.string));
  }
  return out;
}

/// Whether a `</?name` match in JS/TS is plausibly JSX rather than a
/// comparison or generic type argument (`a<b`, `Array<string>`).
const Set<String> _jsxPrefixWords = {
  'return',
  'yield',
  'await',
  'case',
  'default',
  'else',
  'do',
  'in',
  'of',
};

bool _looksLikeJsxTag(String source, int start, String text) {
  var i = start - 1;
  while (i >= 0 && (source[i] == ' ' || source[i] == '\t' || source[i] == '\n' || source[i] == '\r')) {
    i--;
  }
  if (i < 0) return true;
  final prev = source[i];
  if (prev == ')' || prev == ']') return false;
  final isIdentChar = RegExp(r'[A-Za-z0-9_$]').hasMatch(prev);
  if (!isIdentChar) return true;
  // Previous token is an identifier: allow only expression-introducing words.
  var w = i;
  while (w >= 0 && RegExp(r'[A-Za-z0-9_$]').hasMatch(source[w])) {
    w--;
  }
  return _jsxPrefixWords.contains(source.substring(w + 1, i + 1));
}

SyntaxToken _classifyWord(
  CodeLanguage language,
  String source,
  int start,
  int end,
  String word,
  _LexState state,
) {
  SyntaxToken make(SyntaxTokenKind kind) {
    state.lastSignificant = word;
    state.lastKind = kind;
    return SyntaxToken(start, end, kind);
  }

  final keywords = LanguageKeywords.forLanguage(language);
  final upper = word.toUpperCase();

  // 1) Language keywords (SQL is case-insensitive).
  final isKeyword = language == CodeLanguage.sql
      ? keywords.contains(upper)
      : keywords.contains(word);
  if (isKeyword) {
    _resetExpectations(state);
    final lower = word.toLowerCase();
    if (_functionDeclKeywords.contains(lower)) state.expectFunction = true;
    if (_typeDeclKeywords.contains(lower)) state.expectType = true;
    return make(SyntaxTokenKind.keyword);
  }

  // 2) JSON / YAML literals.
  if (language == CodeLanguage.json && _jsonLiterals.contains(word)) {
    _resetExpectations(state);
    return make(SyntaxTokenKind.keyword);
  }
  if (language == CodeLanguage.yaml &&
      _yamlLiterals.contains(word.toLowerCase())) {
    _resetExpectations(state);
    return make(SyntaxTokenKind.keyword);
  }

  // 3) Identifier after class/struct/interface/new/extends/definition keyword.
  if (state.expectType) {
    _resetExpectations(state);
    return make(SyntaxTokenKind.typeName);
  }
  if (state.expectFunction) {
    _resetExpectations(state);
    return make(SyntaxTokenKind.functionName);
  }

  final nextChar = end < source.length ? source[end] : null;
  final nextNonSpace = _nextNonSpaceChar(source, end);

  // 4) Keys in JSON/YAML/JS object literals and CSS declarations.
  if (language == CodeLanguage.json || language == CodeLanguage.yaml) {
    if (nextNonSpace == ':' && _isKeyPosition(language, source, start)) {
      return make(SyntaxTokenKind.key);
    }
  }
  if ((language == CodeLanguage.javascript ||
          language == CodeLanguage.typescript) &&
      nextChar == ':') {
    return make(SyntaxTokenKind.key);
  }
  if (language == CodeLanguage.css && state.cssInBlock && nextNonSpace == ':') {
    return make(SyntaxTokenKind.typeName);
  }
  if (language == CodeLanguage.css &&
      (state.lastSignificant == '.' || state.lastSignificant == '#')) {
    // Class / id selectors (`.box`, `#footer`; hex colors are lexed earlier).
    return make(SyntaxTokenKind.typeName);
  }
  if (language == CodeLanguage.css &&
      state.lastKind == SyntaxTokenKind.number &&
      _cssUnits.contains(word.toLowerCase())) {
    return make(SyntaxTokenKind.typeName);
  }

  // 5) HTML/XML/JSX attribute names inside a tag.
  if ((language == CodeLanguage.html || language == CodeLanguage.xml) &&
      state.inTag) {
    return make(SyntaxTokenKind.attribute);
  }
  if ((language == CodeLanguage.javascript ||
          language == CodeLanguage.typescript) &&
      state.inTag &&
      (nextChar == '=' || nextNonSpace == '=')) {
    return make(SyntaxTokenKind.attribute);
  }

  // 6) Function calls / definitions.
  if (nextChar == '(') {
    return make(SyntaxTokenKind.functionName);
  }

  // 7) Member access after `.`, `->`, `::`.
  if (state.lastSignificant == '.' ||
      state.lastSignificant == '->' ||
      state.lastSignificant == '::') {
    return make(SyntaxTokenKind.typeName);
  }

  // 8) PascalCase identifiers look like type names in code languages only.
  // Markup/prose/config text keeps its plain color (e.g. `<p>Hi</p>`).
  const pascalCaseLanguages = {
    CodeLanguage.python,
    CodeLanguage.javascript,
    CodeLanguage.typescript,
    CodeLanguage.c,
    CodeLanguage.cpp,
    CodeLanguage.java,
    CodeLanguage.csharp,
    CodeLanguage.php,
  };
  if (pascalCaseLanguages.contains(language) && word.isNotEmpty) {
    final code = word.codeUnitAt(0);
    if (code >= 65 && code <= 90) {
      return make(SyntaxTokenKind.typeName);
    }
  }

  return make(SyntaxTokenKind.plain);
}

bool _isKeyPosition(CodeLanguage language, String source, int index) {
  if (language == CodeLanguage.json) return true;
  if (language != CodeLanguage.yaml) return true;
  var lineStart = index;
  while (lineStart > 0 && source[lineStart - 1] != '\n') {
    lineStart--;
  }
  final prefix = source.substring(lineStart, index);
  return RegExp(r'^[ \t]*(?:-[ \t]+)*$').hasMatch(prefix);
}

String? _nextNonSpaceChar(String source, int index) {
  var i = index;
  while (i < source.length) {
    final ch = source[i];
    if (ch == ' ' || ch == '\t' || ch == '\r') {
      i++;
      continue;
    }
    return ch;
  }
  return null;
}
