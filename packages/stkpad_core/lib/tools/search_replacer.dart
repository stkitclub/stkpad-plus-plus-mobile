/// Regex search/replace helpers with capture-group expansion and safe handling
/// of zero-width matches (used by the Find & Replace sheet and covered by tests).
class SearchReplacer {
  SearchReplacer._();

  /// Expands `$0`/`$&`, `$1..$99`, `${name}` and `$$` against [match].
  /// Unknown groups are left untouched so user literals such as `$100` survive.
  static String expandReplacement(String replacement, Match match) {
    if (!replacement.contains(r'$')) return replacement;
    final out = StringBuffer();
    var i = 0;
    while (i < replacement.length) {
      final ch = replacement[i];
      if (ch != r'$' || i + 1 >= replacement.length) {
        out.write(ch);
        i++;
        continue;
      }
      final next = replacement[i + 1];
      if (next == r'$') {
        out.write(r'$');
        i += 2;
        continue;
      }
      if (next == '&') {
        out.write(match.group(0) ?? '');
        i += 2;
        continue;
      }
      if (next == '{') {
        final end = replacement.indexOf('}', i + 2);
        if (end > i + 2) {
          final name = replacement.substring(i + 2, end);
          final value = _groupValue(match, name);
          if (value != null) {
            out.write(value);
            i = end + 1;
            continue;
          }
        }
      }
      if (_isDigit(next)) {
        var end = i + 1;
        while (end < replacement.length && end < i + 3 && _isDigit(replacement[end])) {
          end++;
        }
        // Prefer two-digit group when it exists, otherwise fall back to one digit.
        var index = replacement.substring(i + 1, end);
        String? value = _groupValue(match, index);
        if (value == null && index.length == 2) {
          index = replacement.substring(i + 1, i + 2);
          value = _groupValue(match, index);
          if (value != null) end = i + 2;
        }
        if (value != null) {
          out.write(value);
          i = end;
          continue;
        }
      }
      out.write(ch);
      i++;
    }
    return out.toString();
  }

  static bool _isDigit(String c) {
    final code = c.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }

  static String? _groupValue(Match match, String key) {
    if (key == '0') return match.group(0) ?? '';
    final index = int.tryParse(key);
    if (index != null) {
      if (index < 0 || index > match.groupCount) return null;
      return match.group(index) ?? '';
    }
    if (match is RegExpMatch) {
      try {
        return match.namedGroup(key) ?? '';
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Replaces the first non-empty match of [re] in [source] with the expanded
  /// [replacement]. Zero-width matches are skipped (not treated as replacements).
  static String? replaceFirstNonEmpty(
    String source,
    RegExp re,
    String replacement,
  ) {
    for (final m in re.allMatches(source)) {
      if (m.end <= m.start) continue;
      final expanded = expandReplacement(replacement, m);
      return source.replaceRange(m.start, m.end, expanded);
    }
    return null;
  }

  /// Replaces all non-empty matches at once. Zero-width matches are kept as-is.
  static ({String text, int count}) replaceAllNonEmpty(
    String source,
    RegExp re,
    String replacement,
  ) {
    var count = 0;
    final text = source.replaceAllMapped(re, (m) {
      if (m.end <= m.start) return m.group(0) ?? '';
      count++;
      return expandReplacement(replacement, m);
    });
    return (text: text, count: count);
  }
}
