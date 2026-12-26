import 'package:xml/xml.dart';

import 'raw_diagnostic.dart';

/// XML scanner backed by the mature `package:xml` parser.
void scanXml(String source, RawDiagnosticSink sink) {
  try {
    XmlDocument.parse(source);
    return;
  } on XmlTagException catch (e) {
    final pos = (e.position ?? 0).clamp(0, source.length);
    final expected = e.expectedName;
    final actual = e.actualName;
    if (expected != null && actual == null) {
      sink.error('xml.unclosedTag', pos, expected.length,
          'diagnostics.xmlUnclosedTag', params: {'tag': expected});
    } else if (expected != null && actual != null) {
      sink.error('xml.mismatchedTag', pos, actual.isEmpty ? 1 : actual.length,
          'diagnostics.xmlMismatchedTag',
          params: {'expected': expected, 'found': actual});
    } else if (actual != null) {
      sink.error('xml.syntax', pos, actual.length, 'diagnostics.xmlSyntax',
          params: {'message': e.message});
    } else {
      sink.error('xml.syntax', pos, 0, 'diagnostics.xmlSyntax',
          params: {'message': e.message});
    }
  } on XmlParserException catch (e) {
    final pos = (e.position ?? 0).clamp(0, source.length);
    final quote = _findUnclosedAttributeQuote(source);
    if (quote != null) {
      sink.error('xml.attributeQuote', quote, 1,
          'diagnostics.xmlAttributeQuote');
    } else {
      sink.error('xml.syntax', pos, pos < source.length ? 1 : 0,
          'diagnostics.xmlSyntax', params: {'message': _friendlyXmlMessage(e.message)});
    }
  } on XmlException catch (e) {
    sink.error('xml.syntax', 0, 0, 'diagnostics.xmlSyntax',
        params: {'message': e.message});
  } catch (e) {
    sink.error('xml.syntax', 0, 0, 'diagnostics.xmlSyntax',
        params: {'message': '$e'});
  }
}

String _friendlyXmlMessage(String raw) {
  // `"..." expected` from the petitparser grammar is noisy; keep it short.
  final m = RegExp(r'^"(.+)" expected').firstMatch(raw);
  if (m != null) return m.group(1)!;
  return raw;
}

/// Returns the offset of the opening quote of an attribute that is never
/// closed, or null when all attribute quotes are balanced. Runs only after the
/// XML parser already failed, so valid documents are never affected.
int? _findUnclosedAttributeQuote(String s) {
  final n = s.length;
  var i = 0;
  while (i < n) {
    if (s.codeUnitAt(i) != 0x3C /* < */) {
      i++;
      continue;
    }
    if (s.startsWith('<!--', i)) {
      final end = s.indexOf('-->', i + 4);
      i = end < 0 ? n : end + 3;
      continue;
    }
    if (s.startsWith('<![CDATA[', i)) {
      final end = s.indexOf(']]>', i + 9);
      i = end < 0 ? n : end + 3;
      continue;
    }
    if (s.startsWith('<?', i)) {
      final end = s.indexOf('?>', i + 2);
      i = end < 0 ? n : end + 2;
      continue;
    }
    if (s.startsWith('<!', i)) {
      final end = s.indexOf('>', i + 2);
      i = end < 0 ? n : end + 1;
      continue;
    }
    var p = i + 1;
    if (p < n && s.codeUnitAt(p) == 0x2F /* / */) {
      final end = s.indexOf('>', p);
      i = end < 0 ? n : end + 1;
      continue;
    }
    if (p >= n || !_isNameStart(s.codeUnitAt(p))) {
      i++;
      continue;
    }
    while (p < n && _isNameChar(s.codeUnitAt(p))) {
      p++;
    }
    // Attributes.
    while (p < n) {
      final c = s.codeUnitAt(p);
      if (c == 0x3E /* > */) {
        p++;
        break;
      }
      if (c == 0x2F /* / */) {
        p++;
        continue;
      }
      if (!_isNameChar(c)) {
        p++;
        continue;
      }
      while (p < n && _isNameChar(s.codeUnitAt(p))) {
        p++;
      }
      while (p < n && _isWhite(s.codeUnitAt(p))) {
        p++;
      }
      if (p < n && s.codeUnitAt(p) == 0x3D /* = */) {
        p++;
        while (p < n && _isWhite(s.codeUnitAt(p))) {
          p++;
        }
        if (p < n && (s.codeUnitAt(p) == 0x22 || s.codeUnitAt(p) == 0x27)) {
          final quote = s.codeUnitAt(p);
          final close = s.indexOf(String.fromCharCode(quote), p + 1);
          if (close < 0) return p;
          p = close + 1;
        }
      }
    }
    i = p;
  }
  return null;
}

bool _isNameStart(int c) =>
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c == 0x5F ||
    c == 0x3A ||
    c > 0x7F;

bool _isNameChar(int c) =>
    _isNameStart(c) || (c >= 0x30 && c <= 0x39) || c == 0x2D || c == 0x2E;

bool _isWhite(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

// ---------------------------------------------------------------------------
// HTML
// ---------------------------------------------------------------------------

/// Lightweight HTML5-aware tag scanner: void elements, optional end tags,
/// raw-text elements (`script`, `style`, `textarea`, `title`), comments and
/// doctypes are understood so that valid HTML never produces diagnostics.
void scanHtml(String source, RawDiagnosticSink sink) {
  try {
    _HtmlScanner(source, sink).run();
  } catch (_) {
    // Never let a scanner bug reach the editor.
  }
}

const Set<String> _voidElements = {
  'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta',
  'param', 'source', 'track', 'wbr',
};

const Set<String> _rawTextElements = {'script', 'style', 'textarea', 'title'};

/// Tags whose end tag may be omitted.
const Set<String> _optionalEndTags = {
  'html', 'head', 'body', 'p', 'li', 'dt', 'dd', 'option', 'optgroup', 'tr',
  'td', 'th', 'thead', 'tbody', 'tfoot', 'colgroup', 'rb', 'rt', 'rtc', 'rp',
};

/// Block-level start tags that implicitly close an open `<p>`.
const Set<String> _closesParagraph = {
  'address', 'article', 'aside', 'blockquote', 'details', 'dialog', 'div',
  'dl', 'fieldset', 'figcaption', 'figure', 'footer', 'form', 'h1', 'h2', 'h3',
  'h4', 'h5', 'h6', 'header', 'hgroup', 'hr', 'main', 'menu', 'nav', 'ol', 'p',
  'pre', 'section', 'table', 'ul',
};

class _OpenTag {
  final String name;
  final int offset;
  final int nameLength;
  _OpenTag(this.name, this.offset, this.nameLength);

  bool get optional => _optionalEndTags.contains(name);
}

class _HtmlScanner {
  final String s;
  final int n;
  final RawDiagnosticSink sink;
  final List<_OpenTag> stack = [];
  int i = 0;

  _HtmlScanner(this.s, this.sink) : n = s.length;

  void run() {
    while (i < n) {
      final c = s.codeUnitAt(i);
      if (c != 0x3C /* < */) {
        i++;
        continue;
      }
      if (i + 1 >= n) {
        i++;
        continue;
      }
      final next = s.codeUnitAt(i + 1);
      if (next == 0x21 /* ! */) {
        _handleDeclaration();
      } else if (next == 0x3F /* ? */) {
        _handleProcessingInstruction();
      } else if (next == 0x2F /* / */) {
        _handleClosingTag();
      } else if (_isAsciiLetter(next)) {
        _handleOpeningTag();
      } else {
        i++;
      }
    }
    // Remaining open tags: only non-optional ones are errors.
    for (final tag in stack) {
      if (!tag.optional) {
        sink.error('html.unclosedTag', tag.offset, 1 + tag.nameLength,
            'diagnostics.htmlUnclosedTag', params: {'tag': tag.name});
      }
    }
  }

  void _handleDeclaration() {
    if (s.startsWith('<!--', i)) {
      final start = i;
      final end = s.indexOf('-->', i + 4);
      if (end < 0) {
        sink.error('html.unterminatedComment', start, 4,
            'diagnostics.unterminatedComment');
        i = n;
      } else {
        i = end + 3;
      }
      return;
    }
    if (s.startsWith('<![CDATA[', i)) {
      final end = s.indexOf(']]>', i + 9);
      if (end < 0) {
        sink.error('html.unterminatedComment', i, 9,
            'diagnostics.unterminatedComment');
        i = n;
      } else {
        i = end + 3;
      }
      return;
    }
    final start = i;
    final end = s.indexOf('>', i + 2);
    if (end < 0) {
      sink.error('html.unterminatedTag', start, 1,
          'diagnostics.unterminatedTag');
      i = n;
    } else {
      i = end + 1;
    }
  }

  void _handleProcessingInstruction() {
    final end = s.indexOf('?>', i + 2);
    if (end >= 0) {
      i = end + 2;
      return;
    }
    final gt = s.indexOf('>', i + 2);
    if (gt < 0) {
      sink.error('html.unterminatedTag', i, 2, 'diagnostics.unterminatedTag');
      i = n;
    } else {
      i = gt + 1;
    }
  }

  void _handleClosingTag() {
    final start = i;
    var p = i + 2;
    if (p >= n || !_isAsciiLetter(s.codeUnitAt(p))) {
      // `</>` or `</ ...` is not a real tag; skip to `>` as a bogus comment.
      final gt = s.indexOf('>', p);
      i = gt < 0 ? n : gt + 1;
      return;
    }
    final nameStart = p;
    while (p < n && _isTagNameChar(s.codeUnitAt(p))) {
      p++;
    }
    final name = s.substring(nameStart, p).toLowerCase();
    final gt = s.indexOf('>', p);
    if (gt < 0) {
      sink.error('html.unterminatedTag', start, 2, 'diagnostics.unterminatedTag');
      i = n;
      return;
    }
    final closeLength = gt + 1 - start;
    i = gt + 1;

    var matchIndex = -1;
    for (var k = stack.length - 1; k >= 0; k--) {
      if (stack[k].name == name) {
        matchIndex = k;
        break;
      }
    }
    if (matchIndex < 0) {
      sink.error('html.unmatchedClose', start,
          closeLength > 80 ? name.length + 3 : closeLength,
          'diagnostics.htmlUnmatchedClose', params: {'tag': name});
      return;
    }
    // Elements above the match.
    if (matchIndex < stack.length - 1) {
      final above = stack.sublist(matchIndex + 1);
      final hasRequiredAbove = above.any((t) => !t.optional);
      if (hasRequiredAbove && !_optionalEndTags.contains(name)) {
        final top = above.last;
        sink.error('html.mismatchedTag', start, name.length + 3,
            'diagnostics.htmlMismatchedTag',
            params: {'expected': top.name, 'found': name});
      }
    }
    stack.removeRange(matchIndex, stack.length);
  }

  void _handleOpeningTag() {
    final start = i;
    var p = i + 1;
    final nameStart = p;
    while (p < n && _isTagNameChar(s.codeUnitAt(p))) {
      p++;
    }
    final name = s.substring(nameStart, p).toLowerCase();
    // Scan attributes up to `>`.
    var selfClosing = false;
    while (p < n) {
      final c = s.codeUnitAt(p);
      if (c == 0x3E /* > */) {
        break;
      }
      if (c == 0x3C /* < */) {
        // A new tag started before this one was closed.
        sink.error('html.unterminatedTag', start, 1 + name.length,
            'diagnostics.unterminatedTag');
        i = p;
        return;
      }
      if (c == 0x22 || c == 0x27) {
        final close = s.indexOf(String.fromCharCode(c), p + 1);
        if (close < 0) {
          sink.error('html.unterminatedTag', start, 1 + name.length,
              'diagnostics.unterminatedTag');
          i = n;
          return;
        }
        p = close + 1;
        continue;
      }
      p++;
    }
    if (p >= n) {
      sink.error('html.unterminatedTag', start, 1 + name.length,
          'diagnostics.unterminatedTag');
      i = n;
      return;
    }
    // Determine `/>`.
    var q = p - 1;
    while (q > nameStart && _isWhite(s.codeUnitAt(q))) {
      q--;
    }
    if (q >= nameStart && s.codeUnitAt(q) == 0x2F /* / */) selfClosing = true;
    i = p + 1;

    if (_voidElements.contains(name) || selfClosing) return;

    // Implicitly close optional elements.
    _autoClose(name);

    final tag = _OpenTag(name, start, name.length);
    if (_rawTextElements.contains(name)) {
      // Find the matching closing tag (case-insensitive).
      final closeOffset = _findRawTextClose(p + 1, name);
      if (closeOffset < 0) {
        sink.error('html.unclosedTag', start, 1 + name.length,
            'diagnostics.htmlUnclosedTag', params: {'tag': name});
        i = n;
        return;
      }
      i = closeOffset;
      stack.add(tag);
      return;
    }
    stack.add(tag);
  }

  int _findRawTextClose(int from, String name) {
    final lower = s.toLowerCase();
    final needle = '</$name';
    var at = lower.indexOf(needle, from);
    while (at >= 0) {
      final after = at + needle.length;
      if (after >= n) return at;
      final ch = s.codeUnitAt(after);
      if (!_isTagNameChar(ch)) {
        // The scanner continues at `</`, which processes the closing tag and
        // pops the raw tag from the stack.
        return at;
      }
      at = lower.indexOf(needle, at + 2);
    }
    return -1;
  }

  void _autoClose(String name) {
    if (stack.isEmpty) return;
    bool topIs(Set<String> names) => stack.isNotEmpty && names.contains(stack.last.name);

    // Close an open <p> when a block-level element starts.
    if (_closesParagraph.contains(name)) {
      while (topIs(const {'p'})) {
        stack.removeLast();
      }
    }
    if (name == 'li') {
      if (topIs(const {'li'})) stack.removeLast();
    } else if (name == 'dt' || name == 'dd') {
      while (topIs(const {'dt', 'dd'})) {
        stack.removeLast();
      }
    } else if (name == 'option') {
      if (topIs(const {'option'})) stack.removeLast();
    } else if (name == 'optgroup') {
      while (topIs(const {'option', 'optgroup'})) {
        stack.removeLast();
      }
    } else if (name == 'tr') {
      while (topIs(const {'td', 'th', 'tr'})) {
        stack.removeLast();
      }
    } else if (name == 'td' || name == 'th') {
      while (topIs(const {'td', 'th'})) {
        stack.removeLast();
      }
    } else if (name == 'thead' || name == 'tbody' || name == 'tfoot') {
      while (topIs(const {'td', 'th', 'tr', 'thead', 'tbody', 'tfoot'})) {
        stack.removeLast();
      }
    } else if (name == 'body') {
      while (topIs(const {'head'})) {
        stack.removeLast();
      }
    }
  }
}

bool _isAsciiLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

bool _isTagNameChar(int c) =>
    _isAsciiLetter(c) || (c >= 0x30 && c <= 0x39) || c == 0x2D || c == 0x3A || c == 0x5F;
