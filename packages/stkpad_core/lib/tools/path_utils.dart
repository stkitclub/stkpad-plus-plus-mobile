/// Filename and workspace path helpers shared by the editor, file browser and tests.
class PathUtils {
  PathUtils._();

  static final RegExp _invalidChars = RegExp(r'[\\/:*?"<>|\x00-\x1F]');

  /// True when [name] is a single path segment that cannot escape its parent folder.
  static bool isValidEntityName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == '.' || trimmed == '..') return false;
    if (trimmed.contains('/') || trimmed.contains('\\')) return false;
    if (trimmed.contains('..')) return false;
    if (_invalidChars.hasMatch(trimmed)) return false;
    // Windows reserved device names (CON, PRN, AUX, NUL, COM1..9, LPT1..9)
    final base = trimmed.split('.').first.toUpperCase();
    if (RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$').hasMatch(base)) {
      return false;
    }
    return true;
  }

  /// Converts an arbitrary tab title into a safe single filename segment.
  static String sanitizeFileName(String input, {String fallback = 'untitled.txt'}) {
    var name = input.trim().replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_');
    name = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    while (name.startsWith('.')) {
      name = name.substring(1);
    }
    if (name.isEmpty) return fallback;
    if (name.length > 120) {
      final dot = name.lastIndexOf('.');
      final ext = (dot > 0 && name.length - dot <= 10) ? name.substring(dot) : '';
      name = '${name.substring(0, 120 - ext.length)}$ext';
    }
    if (!isValidEntityName(name)) {
      name = name.replaceAll('..', '_');
      if (!isValidEntityName(name)) return fallback;
    }
    return name;
  }

  /// Normalizes separators and resolves `.` / `..` segments so containment
  /// checks cannot be bypassed with `/root/../elsewhere` style paths.
  static String normalize(String path) {
    final unified = path.replaceAll('\\', '/');
    final absolute = unified.startsWith('/');
    final parts = unified.split('/');
    final out = <String>[];
    String? drive;
    for (final part in parts) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (out.isNotEmpty && out.last != '..') {
          out.removeLast();
        } else if (!absolute && drive == null) {
          out.add('..');
        }
        continue;
      }
      if (drive == null && out.isEmpty && part.length >= 2 && part.endsWith(':')) {
        drive = part;
        continue;
      }
      out.add(part);
    }
    final prefix = drive != null
        ? '$drive/'
        : absolute
            ? '/'
            : '';
    final body = out.join('/');
    if (body.isEmpty) return prefix.isEmpty ? '.' : prefix;
    return '$prefix$body';
  }

  /// Whether [candidate] resolves to [root] itself or a descendant of [root].
  static bool isWithinRoot(String root, String candidate) {
    final r = normalize(root);
    final c = normalize(candidate);
    if (r == c) return true;
    final prefix = r.endsWith('/') ? r : '$r/';
    return c.startsWith(prefix);
  }
}
