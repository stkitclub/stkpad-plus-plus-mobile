import 'dart:convert';
import 'dart:io';

import 'package:stkpad_core/stkpad_core.dart' show EditingOps, SearchMatch;

/// One text file that matched during a folder-wide search.
class FolderSearchHit {
  const FolderSearchHit({
    required this.path,
    required this.name,
    required this.matches,
  });

  final String path;
  final String name;
  final List<SearchMatch> matches;
}

/// Recursive, offline, cross-file search over a local folder.
///
/// Binary files, generated folders and very large files are skipped so a
/// search over a typical project stays fast and never throws for a single
/// unreadable file. Invalid regular expressions still raise [FormatException]
/// so the Find & Replace sheet can show the regex error.
class FolderSearch {
  FolderSearch._();

  static const int maxFiles = 400;
  static const int maxFileBytes = 1024 * 1024;
  static const int maxMatchesPerFile = 200;

  static const Set<String> skippedDirectories = {
    '.git',
    '.dart_tool',
    '.idea',
    '.gradle',
    'build',
    'node_modules',
  };

  static const Set<String> binaryExtensions = {
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.bmp',
    '.ico',
    '.tif',
    '.tiff',
    '.mp3',
    '.wav',
    '.ogg',
    '.flac',
    '.aac',
    '.m4a',
    '.mp4',
    '.mkv',
    '.avi',
    '.mov',
    '.webm',
    '.pdf',
    '.zip',
    '.rar',
    '.7z',
    '.gz',
    '.tar',
    '.bz2',
    '.xz',
    '.exe',
    '.dll',
    '.so',
    '.dylib',
    '.bin',
    '.dat',
    '.class',
    '.jar',
    '.apk',
    '.aab',
    '.ipa',
    '.ttf',
    '.otf',
    '.woff',
    '.woff2',
    '.db',
    '.sqlite',
    '.iso',
    '.dmg',
    '.msi',
  };

  /// Scans [rootPath] recursively and returns one hit per matching file.
  static List<FolderSearchHit> search(
    String rootPath,
    String pattern, {
    bool regex = false,
    bool caseSensitive = true,
    bool wholeWord = false,
  }) {
    if (pattern.isEmpty) return const [];
    final root = Directory(rootPath);
    if (!root.existsSync()) return const [];
    final files = <File>[];
    _collect(root, files);

    final hits = <FolderSearchHit>[];
    for (final file in files) {
      final name = _baseName(file.path);
      if (_isBinaryName(name)) continue;
      final String normalized;
      try {
        if (file.lengthSync() > maxFileBytes) continue;
        var text = utf8.decode(file.readAsBytesSync(), allowMalformed: true);
        if (text.startsWith('\uFEFF')) text = text.substring(1);
        normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      } catch (_) {
        continue;
      }
      // FormatException from an invalid regex must reach the caller.
      final matches = EditingOps.searchInRange(
        normalized,
        pattern,
        regex: regex,
        caseSensitive: caseSensitive,
        wholeWord: wholeWord,
        maxMatches: maxMatchesPerFile,
      );
      if (matches.isNotEmpty) {
        hits.add(FolderSearchHit(path: file.path, name: name, matches: matches));
      }
    }
    return hits;
  }

  static void _collect(Directory dir, List<File> out) {
    if (out.length >= maxFiles) return;
    final List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    entries.sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entries) {
      if (out.length >= maxFiles) return;
      if (entity is Directory) {
        if (skippedDirectories.contains(_baseName(entity.path))) continue;
        _collect(entity, out);
      } else if (entity is File) {
        out.add(entity);
      }
    }
  }

  static bool _isBinaryName(String name) {
    final lower = name.toLowerCase();
    for (final ext in binaryExtensions) {
      if (lower.endsWith(ext)) return true;
    }
    return false;
  }

  static String _baseName(String path) {
    final parts = path.split(RegExp(r'[\\/]'));
    return parts.isEmpty ? path : parts.last;
  }
}
