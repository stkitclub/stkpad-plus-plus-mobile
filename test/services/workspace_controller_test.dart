import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/encoding/text_encodings.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late WorkspaceController ws;

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_ws_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    SharedPreferences.setMockInitialValues({});
    ws = WorkspaceController();
  });

  tearDown(() {
    ws.dispose();
    try {
      tempRoot.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> flushSession() => ws.persistSession(immediate: true);

  test('openLocalFile preserves CRLF and encoding across save', () async {
    final source = File('${tempRoot.path}${Platform.pathSeparator}win.txt');
    const text = 'line one\r\nline two\r\n';
    await source.writeAsBytes(TextEncodingCodec.encode(text, AppEncoding.utf16le));

    final tab = await ws.openLocalFile(source.path);
    expect(tab, isNotNull);
    expect(tab!.lineEnding, 'CRLF');
    expect(tab.content, 'line one\nline two\n');
    expect(tab.encoding, AppEncoding.utf16le);
    expect(tab.isDirty, isFalse);

    tab.insertSnippet('!');
    expect(tab.isDirty, isTrue);
    expect(await ws.saveTab(tab), isTrue);
    expect(tab.isDirty, isFalse);
    final written = await source.readAsBytes();
    expect(written,
        TextEncodingCodec.encode('line one\r\nline two\r\n!', AppEncoding.utf16le));
  });

  test('openLocalFile returns null for a missing file', () async {
    final missing = '${tempRoot.path}${Platform.pathSeparator}nope.txt';
    expect(await ws.openLocalFile(missing), isNull);
    expect(ws.tabs, isEmpty);
  });

  test('saveTab never clobbers another open tab with the same title', () async {
    final first = ws.newTab(title: 'notes.txt', content: 'one');
    expect(await ws.saveTab(first), isTrue);
    final second = ws.newTab(title: 'notes.txt', content: 'two');
    expect(await ws.saveTab(second), isTrue);

    expect(first.filePath, endsWith('notes.txt'));
    expect(second.filePath, isNot(first.filePath));
    expect(second.filePath, endsWith('notes_2.txt'));
    expect(await File(first.filePath!).readAsString(), 'one');
    expect(await File(second.filePath!).readAsString(), 'two');
  });

  test('saveTab uses sanitized titles inside the workspace and creates parents', () async {
    final nested = ws.newTab(title: '../evil/name?.txt', content: 'x');
    expect(await ws.saveTab(nested), isTrue);
    final dir = await ws.getWorkspaceDir();
    expect(nested.filePath, isNotNull);
    expect(nested.filePath!.startsWith(dir.path), isTrue);
    expect(nested.filePath!.contains('..'), isFalse);
    expect(await File(nested.filePath!).exists(), isTrue);
  });

  test('saveTab returns false for read-only tabs', () async {
    final tab = ws.newTab(title: 'ro.txt', content: 'x')..isReadOnly = true;
    expect(await ws.saveTab(tab), isFalse);
    expect(tab.filePath, isNull);
  });

  test('new untitled tabs have unique titles and advance the counter', () {
    final a = ws.newTab();
    final b = ws.newTab();
    expect(a.title, 'untitled_1.txt');
    expect(b.title, 'untitled_2.txt');
    expect(a.id, isNot(b.id));
  });

  test('initialize restores session, active tab and untitled counter', () async {
    final restoredJson = json.encode([
      {
        'id': 'restored-1',
        'title': 'untitled_3.py',
        'content': 'print(1)',
        'encoding': 'utf8',
        'language': 'python',
        'isPinned': false,
        'isDirty': false,
        'isReadOnly': false,
        'lineEnding': 'LF',
      },
      {
        'id': 'restored-2',
        'title': 'b.txt',
        'content': 'b',
        'encoding': 'utf8',
        'language': 'plainText',
        'isPinned': false,
        'isDirty': true,
        'isReadOnly': false,
        'lineEnding': 'CRLF',
      },
    ]);
    SharedPreferences.setMockInitialValues({
      'stkpad_session_tabs': restoredJson,
      'stkpad_active_tab_id': 'restored-2',
    });
    final restored = WorkspaceController();
    await restored.initialize(restoreSession: true);

    expect(restored.tabs.length, 2);
    expect(restored.activeTab!.id, 'restored-2');
    expect(restored.activeTab!.isDirty, isTrue);
    expect(restored.tabs.first.lineEnding, 'LF');

    final fresh = restored.newTab();
    expect(fresh.title, isNot('untitled_3.py'));
    expect(fresh.title, 'untitled_4.txt');
    restored.dispose();
  });

  test('closeTab keeps the same tab active when closing an earlier tab', () {
    final a = ws.newTab(title: 'a.txt');
    final b = ws.newTab(title: 'b.txt');
    final c = ws.newTab(title: 'c.txt');
    ws.selectTab(ws.tabs.indexOf(c));
    expect(ws.activeTab, c);

    ws.closeTab(ws.tabs.indexOf(a));
    expect(ws.activeTab, c);
    expect(ws.tabs, [b, c]);

    ws.closeTab(ws.tabs.indexOf(b));
    expect(ws.activeTab, c);
  });

  test('closableSavedTabs excludes dirty and pinned tabs', () {
    final clean = ws.newTab(title: 'clean.txt');
    final dirty = ws.newTab(title: 'dirty.txt', content: 'x');
    dirty.insertSnippet('y');
    final pinned = ws.newTab(title: 'pinned.txt')..isPinned = true;
    final closable = ws.closableSavedTabs();
    expect(closable, contains(clean));
    expect(closable, isNot(contains(dirty)));
    expect(closable, isNot(contains(pinned)));
  });

  test('renameTab renames backing file and avoids overwriting existing files', () async {
    final tab = ws.newTab(title: 'old.txt', content: 'old');
    await ws.saveTab(tab);
    final oldPath = tab.filePath!;

    await ws.renameTab(ws.tabs.indexOf(tab), 'new.txt');
    expect(tab.title, 'new.txt');
    expect(tab.filePath, endsWith('new.txt'));
    expect(File(oldPath).existsSync(), isFalse);
    expect(File(tab.filePath!).existsSync(), isTrue);

    // Existing destination must not be overwritten.
    final other = ws.newTab(title: 'other.txt', content: 'other');
    await ws.saveTab(other);
    await expectLater(
      ws.renameTab(ws.tabs.indexOf(tab), 'other.txt'),
      throwsA(isA<FileSystemException>()),
    );
    expect(File(tab.filePath!).readAsStringSync(), 'old');
    expect(File(other.filePath!).readAsStringSync(), 'other');
    expect(tab.title, 'new.txt');
  });

  test('convertEncoding marks dirty and persists session snapshot', () async {
    final tab = ws.newTab(title: 'enc.txt', content: 'abc');
    await ws.convertEncoding(tab, AppEncoding.windows1251);
    expect(tab.encoding, AppEncoding.windows1251);
    expect(tab.isDirty, isTrue);

    await flushSession();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('stkpad_session_tabs');
    expect(raw, isNotNull);
    final decoded = json.decode(raw!) as List<dynamic>;
    expect((decoded.single as Map<String, dynamic>)['encoding'], 'windows1251');
  });

  test('reopenWithEncoding re-decodes stored bytes from disk', () async {
    final source = File('${tempRoot.path}${Platform.pathSeparator}cyr.txt');
    final cyr = TextEncodingCodec.encode('Привет', AppEncoding.windows1251);
    await source.writeAsBytes(cyr);

    final tab = await ws.openLocalFile(source.path, forceEncoding: AppEncoding.windows1251);
    expect(tab!.content, 'Привет');

    // Reopen the same file as UTF-8: bytes are invalid UTF-8, so text changes.
    await ws.reopenWithEncoding(tab, AppEncoding.utf8);
    final same = ws.tabs.first;
    expect(same.encoding, AppEncoding.utf8);
    expect(same.content, isNot('Привет'));
    expect(same.isDirty, isFalse);
  });
}
