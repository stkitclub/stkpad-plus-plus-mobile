import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/tools/folder_search.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('stkpad_folder_search_test_');
  });

  tearDown(() {
    try {
      root.deleteSync(recursive: true);
    } catch (_) {}
  });

  void write(String relative, String content) {
    final file = File('${root.path}${Platform.pathSeparator}$relative');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
  }

  test('scans nested text files and skips binary, generated and large files',
      () {
    write('a.txt', 'needle here\nNEEDLE\n');
    write('sub${Platform.pathSeparator}b.dart', 'const needle = 1;\n');
    write('node_modules${Platform.pathSeparator}c.txt', 'needle\n');
    write('.git${Platform.pathSeparator}config', 'needle\n');
    write('image.png', 'needle');
    write('notes.md', 'nothing to see\n');

    final hits = FolderSearch.search(root.path, 'needle');
    expect(hits.map((h) => h.name).toList(), ['a.txt', 'b.dart']);
    expect(hits.first.matches, hasLength(1));
    expect(hits.first.matches.first.text, 'needle');
    expect(hits.last.matches, hasLength(1));
  });

  test('respects case, whole-word and regex options', () {
    write('sample.txt', 'foo fooBar FOO\n');

    final ci = FolderSearch.search(root.path, 'foo', caseSensitive: false);
    expect(ci.single.matches, hasLength(3));

    final whole = FolderSearch.search(
      root.path,
      'foo',
      caseSensitive: false,
      wholeWord: true,
    );
    expect(whole.single.matches, hasLength(2));

    final regex = FolderSearch.search(
      root.path,
      r'f(o+)',
      regex: true,
    );
    expect(regex.single.matches, hasLength(2));
  });

  test('normalizes BOM and CRLF so match offsets map to normalized text', () {
    write('crlf.txt', '\uFEFFfoo\r\nbar foo\r\n');

    final hits = FolderSearch.search(root.path, 'foo');
    expect(hits.single.matches.map((m) => m.start).toList(), [0, 8]);
    expect(hits.single.matches.every((m) => m.end - m.start == 3), isTrue);
  });

  test('throws FormatException for invalid regex and returns empty for missing folder',
      () {
    write('a.txt', 'abc\n');
    expect(
      () => FolderSearch.search(root.path, '[', regex: true),
      throwsFormatException,
    );
    expect(
      FolderSearch.search('${root.path}${Platform.pathSeparator}missing', 'x'),
      isEmpty,
    );
    expect(FolderSearch.search(root.path, ''), isEmpty);
  });
}
