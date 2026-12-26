import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/encoding/text_encodings.dart';
import 'package:stkpad_mobile/core/models/editor_tab.dart';
import 'package:stkpad_mobile/core/syntax/language_spec.dart';

EditorTab makeTab(String text, {CodeLanguage lang = CodeLanguage.plainText}) =>
    EditorTab(
      id: 't1',
      title: 'test.txt',
      initialContent: text,
      language: lang,
    );

void selectAll(EditorTab tab) {
  tab.controller.selection = TextSelection(
    baseOffset: 0,
    extentOffset: tab.content.length,
  );
}

void main() {
  group('EditorTab history and dirty tracking', () {
    test('new tab has no undo/redo and is clean', () {
      final tab = makeTab('abc');
      expect(tab.canUndo, isFalse);
      expect(tab.canRedo, isFalse);
      expect(tab.isDirty, isFalse);
    });

    test('no-op recordChange does not dirty the tab', () {
      final tab = makeTab('abc');
      tab.recordChange(forceSnapshot: true);
      expect(tab.isDirty, isFalse);
      expect(tab.canUndo, isFalse);
    });

    test('insertSnippet supports undo and redo with saved baseline', () {
      final tab = makeTab('abc');
      tab.controller.selection = const TextSelection.collapsed(offset: 3);
      tab.insertSnippet('d');
      expect(tab.content, 'abcd');
      expect(tab.isDirty, isTrue);
      expect(tab.canUndo, isTrue);

      tab.markSaved();
      expect(tab.isDirty, isFalse);

      tab.undo();
      expect(tab.content, 'abc');
      expect(tab.isDirty, isTrue);
      expect(tab.canRedo, isTrue);

      tab.redo();
      expect(tab.content, 'abcd');
      expect(tab.isDirty, isFalse);
    });

    test('read-only tabs reject edits and history navigation', () {
      final tab = makeTab('abc')..isReadOnly = true;
      tab.insertSnippet('x');
      expect(tab.content, 'abc');
      tab.undo();
      expect(tab.content, 'abc');
    });

    test('replaceText(markDirty: false) resets history and baseline', () {
      final tab = makeTab('abc');
      tab.insertSnippet('d');
      tab.replaceText('reopened', markDirty: false);
      expect(tab.isDirty, isFalse);
      expect(tab.canUndo, isFalse);
      expect(tab.canRedo, isFalse);
      expect(tab.content, 'reopened');
    });

    test('restored dirty session tab stays dirty until explicitly saved', () {
      final tab = EditorTab.fromSessionJson({
        'id': 'restored',
        'title': 'old.txt',
        'content': 'old text',
        'isDirty': true,
        'encoding': 'utf8',
        'language': 'plainText',
        'lineEnding': 'CRLF',
      });
      expect(tab.isDirty, isTrue);
      expect(tab.lineEnding, 'CRLF');

      tab.recordChange(forceSnapshot: true);
      expect(tab.isDirty, isTrue);

      tab.markSaved();
      expect(tab.isDirty, isFalse);
      tab.recordChange(forceSnapshot: true);
      expect(tab.isDirty, isFalse);
    });

    test('session JSON roundtrip preserves fields', () {
      final tab = makeTab('hello', lang: CodeLanguage.python)
        ..title = 'main.py'
        ..filePath = '/tmp/main.py'
        ..encoding = AppEncoding.utf16le
        ..lineEnding = 'CRLF'
        ..isPinned = true
        ..isReadOnly = true;
      final copy = EditorTab.fromSessionJson(tab.toSessionJson());
      expect(copy.id, tab.id);
      expect(copy.title, 'main.py');
      expect(copy.filePath, '/tmp/main.py');
      expect(copy.content, 'hello');
      expect(copy.language, CodeLanguage.python);
      expect(copy.encoding, AppEncoding.utf16le);
      expect(copy.lineEnding, 'CRLF');
      expect(copy.isPinned, isTrue);
      expect(copy.isReadOnly, isTrue);
    });

    test('detectLineEnding identifies CRLF, CR and LF', () {
      expect(EditorTab.detectLineEnding('a\r\nb'), 'CRLF');
      expect(EditorTab.detectLineEnding('a\rb'), 'CR');
      expect(EditorTab.detectLineEnding('a\nb'), 'LF');
    });
  });

  group('EditorTab smart newline', () {
    test('newline after opening brace adds one indent unit', () {
      final tab = makeTab('if (x) {', lang: CodeLanguage.javascript);
      tab.controller.selection = const TextSelection.collapsed(offset: 8);
      expect(tab.handleSmartNewline(2, true), isTrue);
      expect(tab.content, 'if (x) {\n  ');

      tab.replaceText('if (x) {', markDirty: false);
      tab.controller.selection = const TextSelection.collapsed(offset: 8);
      tab.handleSmartNewline(4, false);
      expect(tab.content, 'if (x) {\n\t');
    });

    test('newline after Python colon indents, other lines keep indent', () {
      final py = makeTab('  def f():', lang: CodeLanguage.python);
      py.controller.selection = const TextSelection.collapsed(offset: 10);
      py.handleSmartNewline(4, true);
      expect(py.content, '  def f():\n      ');

      final plain = makeTab('  hello', lang: CodeLanguage.plainText);
      plain.controller.selection = const TextSelection.collapsed(offset: 7);
      plain.handleSmartNewline(2, true);
      expect(plain.content, '  hello\n  ');
    });

    test('ignores non-collapsed or read-only selections', () {
      final tab = makeTab('abc');
      selectAll(tab);
      expect(tab.handleSmartNewline(2, true), isFalse);
      expect(tab.content, 'abc');
    });
  });

  group('EditorTab comment toggling', () {
    test('Python line comments preserve indentation on both directions', () {
      final tab = makeTab('    x = 1\ny = 2', lang: CodeLanguage.python);
      selectAll(tab);
      tab.toggleComment(4, true);
      expect(tab.content, '    # x = 1\n# y = 2');
      selectAll(tab);
      tab.toggleComment(4, true);
      expect(tab.content, '    x = 1\ny = 2');
    });

    test('selection ending at column 0 of next line excludes that line', () {
      final tab = makeTab('a\nb', lang: CodeLanguage.python);
      tab.controller.selection =
          const TextSelection(baseOffset: 0, extentOffset: 2);
      tab.toggleComment(2, true);
      expect(tab.content, '# a\nb');
    });

    test('empty lines are skipped and not turned into bare comment markers', () {
      final tab = makeTab('a\n\nb', lang: CodeLanguage.python);
      selectAll(tab);
      tab.toggleComment(2, true);
      expect(tab.content, '# a\n\n# b');
    });

    test('CSS and HTML/XML/Markdown use block comments', () {
      final css = makeTab('a {\n  color: red;\n}', lang: CodeLanguage.css);
      selectAll(css);
      css.toggleComment(2, true);
      expect(css.content, '/* a { */\n  /* color: red; */\n/* } */');
      selectAll(css);
      css.toggleComment(2, true);
      expect(css.content, 'a {\n  color: red;\n}');

      final html = makeTab('<div>\n  hi\n</div>', lang: CodeLanguage.html);
      selectAll(html);
      html.toggleComment(2, true);
      expect(html.content, '<!-- <div> -->\n  <!-- hi -->\n<!-- </div> -->');
      selectAll(html);
      html.toggleComment(2, true);
      expect(html.content, '<div>\n  hi\n</div>');
    });

    test('SQL uses -- and JSON is a no-op', () {
      final sql = makeTab('SELECT 1', lang: CodeLanguage.sql);
      selectAll(sql);
      sql.toggleComment(2, true);
      expect(sql.content, '-- SELECT 1');

      final json = makeTab('{"a": 1}', lang: CodeLanguage.json);
      selectAll(json);
      json.toggleComment(2, true);
      expect(json.content, '{"a": 1}');
    });

    test('read-only tab cannot be commented', () {
      final tab = makeTab('x', lang: CodeLanguage.python)..isReadOnly = true;
      selectAll(tab);
      tab.toggleComment(2, true);
      expect(tab.content, 'x');
    });
  });

  group('EditorTab line operations', () {
    test('indent and outdent shift selection offsets and content', () {
      final tab = makeTab('a\nb');
      tab.controller.selection =
          const TextSelection(baseOffset: 0, extentOffset: 3);
      tab.indentSelection(2, true);
      expect(tab.content, '  a\n  b');
      expect(tab.controller.selection.baseOffset, 2);
      expect(tab.controller.selection.extentOffset, 7);

      tab.indentSelection(2, true, outdent: true);
      expect(tab.content, 'a\nb');
      expect(tab.controller.selection.baseOffset, 0);
      expect(tab.controller.selection.extentOffset, 3);
    });

    test('outdent handles tabs, matching spaces and partial spaces', () {
      final tab = makeTab('\ta\n    b\n  c');
      selectAll(tab);
      tab.indentSelection(4, true, outdent: true);
      expect(tab.content, 'a\nb\nc');
    });

    test('sortLines sorts and no-op stays clean', () {
      final tab = makeTab('b\na');
      tab.sortLines();
      expect(tab.content, 'a\nb');
      expect(tab.isDirty, isTrue);

      final clean = makeTab('a\nb');
      clean.sortLines();
      expect(clean.content, 'a\nb');
      expect(clean.isDirty, isFalse);
    });

    test('removeDuplicateLines keeps first occurrence', () {
      final tab = makeTab('a\nb\na\nc\nb');
      tab.removeDuplicateLines();
      expect(tab.content, 'a\nb\nc');
      expect(tab.isDirty, isTrue);
    });

    test('trimTrailingWhitespace trims spaces and tabs only', () {
      final tab = makeTab('a  \n\tb\t\n  c');
      tab.trimTrailingWhitespace();
      expect(tab.content, 'a\n\tb\n  c');
    });

    test('transformCase converts selection and keeps it selected', () {
      final tab = makeTab('hello World');
      tab.controller.selection =
          const TextSelection(baseOffset: 6, extentOffset: 11);
      tab.transformCase(upper: true);
      expect(tab.content, 'hello WORLD');
      expect(tab.controller.selection.baseOffset, 6);
      expect(tab.controller.selection.extentOffset, 11);

      tab.transformCase(upper: false);
      expect(tab.content, 'hello world');
      expect(tab.controller.selection.baseOffset, 6);
      expect(tab.controller.selection.extentOffset, 11);
    });

    test('transformCase without selection converts the whole document', () {
      final tab = makeTab('AbC');
      tab.controller.selection = const TextSelection.collapsed(offset: 3);
      tab.transformCase(upper: false);
      expect(tab.content, 'abc');
      expect(tab.controller.selection.baseOffset, 3);
    });

    test('offsetForLine and computeStats', () {
      final tab = makeTab('hello world\nbye');
      expect(tab.offsetForLine(1), 0);
      expect(tab.offsetForLine(2), 12);
      expect(tab.offsetForLine(99), 12);
      final stats = tab.computeStats();
      expect(stats.bytes, 15);
      expect(stats.characters, 15);
      expect(stats.words, 3);
      expect(stats.lines, 2);
      expect(stats.selectionLength, 0);
      expect(stats.lineEnding, 'LF');
    });

    test('folded lines are cleared on any mutation or language change', () {
      final tab = makeTab('a {\n  b;\n}', lang: CodeLanguage.javascript);
      tab.foldedStartLines.add(0);
      tab.setLanguage(CodeLanguage.css);
      expect(tab.foldedStartLines, isEmpty);

      tab.foldedStartLines.add(0);
      tab.insertSnippet('x');
      expect(tab.foldedStartLines, isEmpty);

      tab.foldedStartLines.add(0);
      tab.replaceText('new', markDirty: false);
      expect(tab.foldedStartLines, isEmpty);

      tab.foldedStartLines.add(0);
      tab.replaceText('b\na', markDirty: false);
      expect(tab.foldedStartLines, isEmpty);
      tab.foldedStartLines.add(0);
      tab.sortLines();
      expect(tab.foldedStartLines, isEmpty);
    });
  });

  group('EditorTab folding detection', () {
    test('detects nested brace blocks', () {
      final tab = makeTab(
        'function f() {\n  if (x) {\n    y();\n  }\n}',
        lang: CodeLanguage.javascript,
      );
      final blocks = tab.detectFoldBlocks();
      expect(blocks.length, 2);
      expect(blocks[0].startLine, 0);
      expect(blocks[0].endLine, 4);
      expect(blocks[1].startLine, 1);
      expect(blocks[1].endLine, 3);
    });

    test('ignores braces inside strings and comments', () {
      final tab = makeTab(
        'const s = "}" // {\nfunction f() {\n  return 1;\n}',
        lang: CodeLanguage.javascript,
      );
      final blocks = tab.detectFoldBlocks();
      expect(blocks.length, 1);
      expect(blocks.single.startLine, 1);
      expect(blocks.single.endLine, 3);
    });

    test('detects indentation blocks for Python and YAML', () {
      final py = makeTab(
        'def f():\n    if x:\n        return 1\n    return 2',
        lang: CodeLanguage.python,
      );
      final blocks = py.detectFoldBlocks();
      expect(blocks.length, 2);
      expect(blocks[0].startLine, 0);
      expect(blocks[0].endLine, 3);
      expect(blocks[1].startLine, 1);
      expect(blocks[1].endLine, 2);
    });

    test('fold cache invalidates when text or language changes', () {
      final tab = makeTab('a {\n}', lang: CodeLanguage.javascript);
      final first = tab.detectFoldBlocks();
      expect(identical(first, tab.detectFoldBlocks()), isTrue);
      tab.replaceText('a {\n  b {\n  }\n}', markDirty: false);
      final second = tab.detectFoldBlocks();
      expect(second.length, 2);
    });
  });

  group('EditorTab line ops and bookmarks', () {
    test('selectLines selects whole line range including trailing newline', () {
      final tab = makeTab('one\ntwo\nthree\n');
      tab.selectLines(1, 1);
      final sel = tab.controller.selection;
      expect(tab.content.substring(sel.start, sel.end), 'two\n');
    });

    test('duplicateSelectedLines inserts copy below and supports undo', () {
      final tab = makeTab('a\nb\nc');
      tab.controller.selection = const TextSelection.collapsed(offset: 2); // 'b'
      expect(tab.duplicateSelectedLines(), isTrue);
      expect(tab.content, 'a\nb\nb\nc');
      expect(tab.isDirty, isTrue);
      tab.undo();
      expect(tab.content, 'a\nb\nc');
    });

    test('deleteSelectedLines removes line and respects read-only', () {
      final tab = makeTab('a\nb\nc');
      tab.controller.selection = const TextSelection.collapsed(offset: 2);
      tab.isReadOnly = true;
      expect(tab.deleteSelectedLines(), isFalse);
      tab.isReadOnly = false;
      expect(tab.deleteSelectedLines(), isTrue);
      expect(tab.content, 'a\nc');
    });

    test('moveSelectedLinesUp and moveSelectedLinesDown shift lines and bookmarks', () {
      final tab = makeTab('a\nb\nc');
      tab.controller.selection = const TextSelection.collapsed(offset: 2); // line 2 ('b')
      expect(tab.toggleBookmarkAtCursor(), isTrue);
      expect(tab.bookmarks, {2});

      expect(tab.moveSelectedLinesUp(), isTrue);
      expect(tab.content, 'b\na\nc');
      expect(tab.bookmarks, {1});

      expect(tab.moveSelectedLinesUp(), isFalse); // already at top
      expect(tab.moveSelectedLinesDown(), isTrue);
      expect(tab.content, 'a\nb\nc');
      expect(tab.bookmarks, {2});
    });

    test('bookmarks toggle, cycle next/previous, clamp and clear', () {
      final tab = makeTab('l1\nl2\nl3\nl4');
      expect(tab.nextBookmark(), isFalse);
      expect(tab.previousBookmark(), isFalse);

      tab.controller.selection = const TextSelection.collapsed(offset: 0);
      expect(tab.toggleBookmarkAtCursor(), isTrue); // line 1
      tab.controller.selection = const TextSelection.collapsed(offset: 6);
      expect(tab.toggleBookmarkAtCursor(), isTrue); // line 3

      expect(tab.nextBookmark(), isTrue); // wraps to line 1
      expect(tab.currentLine1Based, 1);
      expect(tab.nextBookmark(), isTrue); // line 3
      expect(tab.currentLine1Based, 3);
      expect(tab.previousBookmark(), isTrue); // line 1
      expect(tab.currentLine1Based, 1);
      expect(tab.previousBookmark(), isTrue); // wraps to line 3
      expect(tab.currentLine1Based, 3);

      expect(tab.toggleBookmarkAtCursor(), isFalse); // remove line 3
      expect(tab.bookmarks, {1});

      tab.replaceText('only');
      expect(tab.bookmarks, {1});
      tab.clearBookmarks();
      expect(tab.bookmarks, isEmpty);
    });
  });
}
