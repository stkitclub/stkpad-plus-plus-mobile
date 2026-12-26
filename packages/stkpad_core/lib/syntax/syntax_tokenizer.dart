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

const String _numLiteral =
    r'(?:0[xX][0-9a-fA-F_]+|0[bB][01_]+|0[oO][0-7_]+|\d[\d_]*(?:\.[\d_]+)?(?:[eE][+-]?\d+)?|\.\d[\d_]*(?:[eE][+-]?\d+)?)(?:[fFdDlLuUjJn]+)?';

// Language-specific literal bodies. Backticks are template literals in
// JavaScript/TypeScript, command substitution in Bash and code spans in
// Markdown — they are never string delimiters in JSON, YAML, Python, SQL, ...
const String _dq = r'"(?:\\.|[^"\\\n])*"';
const String _sq = r"'(?:\\.|[^'\\\n])*'";
const String _bq = r'`(?:\\.|[^`\\])*`';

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
    add('includeLine',
        r'^[ \t]*#[ \t]*(?:include|import)[ \t]*[<"][^>"\n]*[>"]');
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

  // 7) Multi-line literal forms: Python triple-quoted strings, Java text
  //    blocks and C# raw string literals.
  if (language == CodeLanguage.python) {
    add(
      'tripleString',
      r'''(?:\b(?:[rRbBfFuU]{1,2}))?(?:"{3}[\s\S]*?"{3}|'{3}[\s\S]*?'{3})''',
    );
  } else if (language == CodeLanguage.java ||
      language == CodeLanguage.csharp) {
    add('tripleString', r'"{3}[\s\S]*?"{3}');
  }

  // 7b) C# verbatim strings (may span lines, `""` escapes a quote) and C++ raw
  //     strings (`R"delim(...)delim"`).
  if (language == CodeLanguage.csharp) {
    add('verbatimString', r'(?:\$@|@\$|@)"(?:""|[^"])*"');
  }
  if (language == CodeLanguage.cpp) {
    add('rawString',
        r'(?:\b(?:u8|[uUL])?R)"(?<delim>[^()\\\s"]{0,16})\([\s\S]*?\)\k<delim>"');
  }

  // 8) Strings with language-specific prefixes and delimiters.
  switch (language) {
    case CodeLanguage.json:
      // Strict JSON: double-quoted strings only (single quotes are errors).
      add('string', _dq);
      break;
    case CodeLanguage.yaml:
      add('string', '$_dq|$_sq');
      break;
    case CodeLanguage.python:
      add('string', '(?:\\b(?:[rRbBfFuU]{1,2}))?(?:$_dq|$_sq)');
      break;
    case CodeLanguage.javascript:
    case CodeLanguage.typescript:
      add('string', '$_dq|$_sq|$_bq');
      break;
    case CodeLanguage.c:
    case CodeLanguage.cpp:
      add('string', '(?:\\b(?:u8|[uUL]))?(?:$_dq|$_sq)');
      break;
    case CodeLanguage.csharp:
      add('string', r'(?:\$@|@\$|@|\$)?' + '$_dq|$_sq');
      break;
    case CodeLanguage.bash:
      add('string', r'(?:\$)?' + '(?:$_dq|$_sq|$_bq)');
      break;
    case CodeLanguage.sql:
      add('string', r''''(?:''|[^'])*'|"(?:""|[^"])*"''');
      break;
    case CodeLanguage.markdown:
      add('string', r'`[^`\n]+`');
      break;
    case CodeLanguage.html:
    case CodeLanguage.xml:
    case CodeLanguage.css:
    case CodeLanguage.java:
    case CodeLanguage.php:
    case CodeLanguage.plainText:
      add('string', '$_dq|$_sq');
      break;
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

  // 9b) CDATA sections and processing instructions (colored as comments).
  if (language == CodeLanguage.html ||
      language == CodeLanguage.xml ||
      language == CodeLanguage.markdown) {
    add('cdata', r'<!\[CDATA\[[\s\S]*?\]\]>');
    add('pi', r'<\?[\s\S]*?\?>');
  }

  // 10) Markup tags (HTML/XML/JSX/Markdown).
  if (language == CodeLanguage.html ||
      language == CodeLanguage.xml ||
      language == CodeLanguage.javascript ||
      language == CodeLanguage.typescript ||
      language == CodeLanguage.markdown) {
    add('tag', r'</?[A-Za-z][A-Za-z0-9:._-]*|</?>');
  }

  // 11) CSS hex colors (before numbers/operators). Classification decides
  //     between a color (inside a declaration value) and an id selector.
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

  // 14) Identifiers / keywords. CSS identifiers include hyphens so that
  //     hyphenated properties (`border-color`) and custom properties
  //     (`--accent`) stay one token.
  if (language == CodeLanguage.css) {
    add('word', r'(?:--[A-Za-z_][A-Za-z0-9_-]*|-?[A-Za-z_][A-Za-z0-9_-]*)');
  } else {
    add('word', r'[A-Za-z_$][A-Za-z0-9_$]*');
  }

  // 15) Operators and punctuation.
  add(
    'operator',
    r'>>>=|===|!==|>>>|<<=|>>=|\.\.\.|=>|->|::|\?\?=?|\?\.|\+\+|--|\+=|-=|\*=|/=|%=|&=|\|=|\^=|==|!=|<=|>=|&&|\|\||<<|>>|\*\*|[+\-*/%=&|^~!<>?:.()\[\]{},;#]',
  );

  return RegExp(parts.join('|'), multiLine: true);
}

class _LexState {
  String? lastSignificant;
  SyntaxTokenKind? lastKind;
  bool expectType = false;
  bool expectFunction = false;

  /// CSS: depth of `{ ... }` blocks and whether we are inside a declaration
  /// value (after `:` and before `;`/`}`).
  int cssBlockDepth = 0;
  bool cssInValue = false;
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
    case 'verbatimString':
    case 'rawString':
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
    case 'cdata':
    case 'pi':
      return [SyntaxToken(match.start, match.end, SyntaxTokenKind.comment)];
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
      // Only hex digits inside a declaration value are colors; `#abc` in a
      // selector is an id.
      final isColor = state.cssInValue && state.cssBlockDepth > 0;
      final kind =
          isColor ? SyntaxTokenKind.number : SyntaxTokenKind.typeName;
      state.lastKind = kind;
      return [SyntaxToken(match.start, match.end, kind)];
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
      if (language == CodeLanguage.css) {
        if (text == '{') {
          state.cssBlockDepth++;
          state.cssInValue = false;
        } else if (text == '}') {
          if (state.cssBlockDepth > 0) state.cssBlockDepth--;
          state.cssInValue = false;
        } else if (text == ';') {
          state.cssInValue = false;
        } else if (text == ':') {
          state.cssInValue = true;
        }
      }
      if (text == '>' || text == '<') {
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
  while (i >= 0 &&
      (source[i] == ' ' ||
          source[i] == '\t' ||
          source[i] == '\n' ||
          source[i] == '\r')) {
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

/// Member access operators: the next identifier is a member name even if it
/// collides with a keyword (`obj.class`, `ptr->new`, `Base::default`).
bool _isMemberAccess(String? lastSignificant) =>
    lastSignificant == '.' ||
    lastSignificant == '?.' ||
    lastSignificant == '->' ||
    lastSignificant == '::';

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

  // 0) Member names after `.`, `?.`, `->`, `::` come before keyword checks.
  if (_isMemberAccess(state.lastSignificant)) {
    _resetExpectations(state);
    return make(SyntaxTokenKind.typeName);
  }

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
  if (language == CodeLanguage.css &&
      state.cssBlockDepth > 0 &&
      !state.cssInValue &&
      nextNonSpace == ':') {
    // Declaration property, including hyphenated (`border-color`) and custom
    // (`--accent`) properties.
    return make(SyntaxTokenKind.typeName);
  }
  if (language == CodeLanguage.css && state.lastSignificant == '#') {
    // Id selector (`#footer`); hex colors inside values are lexed earlier.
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

  // 7) PascalCase identifiers look like type names in code languages only,
  //    and ALL_CAPS constants keep their plain color.
  //    Markup/prose/config text keeps its plain color (e.g. `<p>Hi</p>`).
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
  if (pascalCaseLanguages.contains(language) && word.length > 1) {
    final first = word.codeUnitAt(0);
    if (first >= 65 && first <= 90) {
      var hasLower = false;
      for (var k = 1; k < word.length; k++) {
        final c = word.codeUnitAt(k);
        if (c >= 97 && c <= 122) {
          hasLower = true;
          break;
        }
      }
      if (hasLower) return make(SyntaxTokenKind.typeName);
    }
  }

  return make(SyntaxTokenKind.plain);
}

bool _isKeyPosition(CodeLanguage language, String source, int index) {
  if (language == CodeLanguage.json) return true;
  if (language != CodeLanguage.yaml) return true;
  // Flow mappings/sequences: `{a: 1, b: 2}` and `[a, b]`.
  var p = index - 1;
  while (p >= 0 && (source[p] == ' ' || source[p] == '\t')) {
    p--;
  }
  if (p >= 0 &&
      (source[p] == '{' || source[p] == '[' || source[p] == ',')) {
    return true;
  }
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
    if (ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n') {
      i++;
      continue;
    }
    return ch;
  }
  return null;
}
