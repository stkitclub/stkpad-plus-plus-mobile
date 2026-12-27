import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/encoding/text_encodings.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/core/syntax/language_spec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late AppSettingsController settings;
  late WorkspaceController ws;

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_a4_test_');
    SharedPreferences.setMockInitialValues({});
    settings = AppSettingsController();
    ws = WorkspaceController(settings: settings);
  });

  tearDown(() {
    ws.dispose();
    settings.dispose();
    try {
      tempRoot.deleteSync(recursive: true);
    } catch (_) {}
  });

  String tempPath(String name) =>
      '${tempRoot.path}${Platform.pathSeparator}$name';

  test('new tabs use the preferred default EOL and encoding', () async {
    await settings.setDefaultLineEnding('CRLF');
    await settings.setDefaultEncoding(AppEncoding.windows1251);

    final tab = ws.newTab(title: 'draft.txt', content: 'привет\nмир');
    expect(tab.lineEnding, 'CRLF');
    expect(tab.encoding, AppEncoding.windows1251);

    final path = tempPath('draft.txt');
    tab.filePath = path;
    expect(await ws.saveTab(tab), isTrue);
    final bytes = await File(path).readAsBytes();
    final expected = TextEncodingCodec.encode(
      'привет\r\nмир',
      AppEncoding.windows1251,
    );
    expect(bytes, expected);
    expect(tab.isDirty, isFalse);
  });

  test('explicit encoding and EOL still win over defaults', () async {
    await settings.setDefaultLineEnding('CRLF');
    await settings.setDefaultEncoding(AppEncoding.windows1251);
    final tab = ws.newTab(
      title: 'legacy.txt',
      content: 'abc',
      encoding: AppEncoding.utf8,
      lineEnding: 'LF',
    );
    expect(tab.encoding, AppEncoding.utf8);
    expect(tab.lineEnding, 'LF');
  });

  test('format on save formats JSON with the configured indent size', () async {
    await settings.setFormatOnSave(true);
    await settings.setTabSize(2);
    final path = tempPath('config.json');
    final tab = ws.newTab(
      title: 'config.json',
      content: '{"name":"STKPad++","ok":true}',
      language: CodeLanguage.json,
      filePath: path,
    );
    expect(await ws.saveTab(tab), isTrue);

    const expected = '{\n  "name": "STKPad++",\n  "ok": true\n}\n';
    expect(tab.content, expected);
    expect(await File(path).readAsString(), expected);
    expect(tab.isDirty, isFalse);
  });

  test('format on save leaves invalid JSON and plain text untouched', () async {
    await settings.setFormatOnSave(true);
    final jsonPath = tempPath('broken.json');
    final broken = ws.newTab(
      title: 'broken.json',
      content: '{"a":',
      language: CodeLanguage.json,
      filePath: jsonPath,
    );
    expect(await ws.saveTab(broken), isTrue);
    expect(broken.content, '{"a":');
    expect(await File(jsonPath).readAsString(), '{"a":');

    final textPath = tempPath('notes.txt');
    final notes = ws.newTab(
      title: 'notes.txt',
      content: '  hello\n',
      filePath: textPath,
    );
    expect(await ws.saveTab(notes), isTrue);
    expect(notes.content, '  hello\n');
  });

  test('format on save is off by default', () async {
    final path = tempPath('plain.json');
    final tab = ws.newTab(
      title: 'plain.json',
      content: '{"a":1}',
      language: CodeLanguage.json,
      filePath: path,
    );
    expect(await ws.saveTab(tab), isTrue);
    expect(tab.content, '{"a":1}');
    expect(await File(path).readAsString(), '{"a":1}');
  });

  test('format on save also applies to HTML and SQL before saving', () async {
    await settings.setFormatOnSave(true);
    final htmlPath = tempPath('page.html');
    final html = ws.newTab(
      title: 'page.html',
      content: '<div><p>Hello</p></div>',
      language: CodeLanguage.html,
      filePath: htmlPath,
    );
    expect(await ws.saveTab(html), isTrue);
    expect(html.content, contains('<div>\n    <p>'));
    expect(html.content, contains('</div>'));

    final sqlPath = tempPath('query.sql');
    final sql = ws.newTab(
      title: 'query.sql',
      content: 'select a from t',
      language: CodeLanguage.sql,
      filePath: sqlPath,
    );
    expect(await ws.saveTab(sql), isTrue);
    expect(sql.content, contains('SELECT a\nFROM t'));
  });

  test('format on save result survives encoding and CRLF output', () async {
    await settings.setFormatOnSave(true);
    await settings.setDefaultLineEnding('CRLF');
    final path = tempPath('win.json');
    final tab = ws.newTab(
      title: 'win.json',
      content: '{"a":1}',
      language: CodeLanguage.json,
      filePath: path,
    );
    expect(tab.lineEnding, 'CRLF');
    expect(await ws.saveTab(tab), isTrue);
    expect(tab.content, '{\n    "a": 1\n}\n');
    expect(
      await File(path).readAsBytes(),
      Uint8List.fromList(utf8.encode('{\r\n    "a": 1\r\n}\r\n')),
    );
  });
}
