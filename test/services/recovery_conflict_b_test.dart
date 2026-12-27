import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late AppSettingsController settings;
  late WorkspaceController ws;

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_b_test_');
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

  test('dirty tabs are autosaved as recovery drafts and offered on startup',
      () async {
    final tab = ws.newTab(title: 'notes.txt', content: 'saved');
    tab.replaceText('unsaved recovery text', cursorOffset: 0);
    await ws.persistSession(immediate: true);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('stkpad_recovery_drafts'),
      contains('unsaved recovery text'),
    );

    final restored = WorkspaceController();
    await restored.initialize(restoreSession: false);
    expect(restored.pendingRecoveryDrafts, hasLength(1));
    // Drafts are not inserted automatically before the user confirms.
    expect(
      restored.tabs.any((t) => t.content == 'unsaved recovery text'),
      isFalse,
    );

    await restored.restoreRecoveryDrafts();
    expect(restored.pendingRecoveryDrafts, isEmpty);
    final recovered = restored.tabs.firstWhere((t) => t.title == 'notes.txt');
    expect(recovered.content, 'unsaved recovery text');
    expect(recovered.isDirty, isTrue);
    restored.dispose();
  });

  test('discardRecoveryDrafts removes the pending drafts', () async {
    final tab = ws.newTab(title: 'notes.txt', content: 'saved');
    tab.replaceText('discard me', cursorOffset: 0);
    await ws.persistSession(immediate: true);

    final restored = WorkspaceController();
    await restored.initialize(restoreSession: false);
    expect(restored.pendingRecoveryDrafts, hasLength(1));
    await restored.discardRecoveryDrafts();
    expect(restored.pendingRecoveryDrafts, isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('stkpad_recovery_drafts'), isNull);
    restored.dispose();
  });

  test('saving a dirty tab clears its recovery draft', () async {
    final tab = ws.newTab(
      title: 'notes.txt',
      content: 'saved',
      filePath: tempPath('notes.txt'),
    );
    tab.replaceText('draft', cursorOffset: 0);
    await ws.persistSession(immediate: true);
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('stkpad_recovery_drafts'), isNotNull);

    expect(await ws.saveTab(tab), isTrue);
    await ws.persistSession(immediate: true);
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('stkpad_recovery_drafts'), isNull);
  });

  test('session-restored dirty tabs are not offered as drafts again',
      () async {
    final tab = ws.newTab(title: 'notes.txt', content: 'saved');
    tab.replaceText('dirty session tab', cursorOffset: 0);
    await ws.persistSession(immediate: true);

    final restored = WorkspaceController();
    await restored.initialize(restoreSession: true);
    expect(restored.pendingRecoveryDrafts, isEmpty);
    expect(
      restored.tabs.any((t) => t.content == 'dirty session tab' && t.isDirty),
      isTrue,
    );
    restored.dispose();
  });

  test('external file change is detected and blocks non-forced save',
      () async {
    final file = File(tempPath('doc.txt'))..writeAsStringSync('original');
    final tab = (await ws.openLocalFile(file.path))!;
    expect(await ws.checkExternalConflict(tab), isNull);

    tab.replaceText('local edit', cursorOffset: 0);
    file.writeAsStringSync('external change');
    final conflict = await ws.checkExternalConflict(tab);
    expect(conflict, isNotNull);
    expect(conflict!.deleted, isFalse);
    expect(conflict.path, file.path);

    await expectLater(
      ws.saveTab(tab),
      throwsA(isA<ExternalChangeConflict>()),
    );
    expect(file.readAsStringSync(), 'external change');

    expect(await ws.saveTab(tab, force: true), isTrue);
    expect(file.readAsStringSync(), 'local edit');
    expect(await ws.checkExternalConflict(tab), isNull);
  });

  test('reloadTabFromDisk loads external content and clears conflict', () async {
    final file = File(tempPath('doc.txt'))..writeAsStringSync('first');
    final tab = (await ws.openLocalFile(file.path))!;
    tab.replaceText('local edits', cursorOffset: 0);

    file.writeAsStringSync('external\nsecond');
    expect(await ws.checkExternalConflict(tab), isNotNull);
    expect(await ws.reloadTabFromDisk(tab), isTrue);
    expect(tab.content, 'external\nsecond');
    expect(tab.isDirty, isFalse);
    expect(await ws.checkExternalConflict(tab), isNull);
  });

  test('deleting the backing file is reported as a deleted conflict', () async {
    final file = File(tempPath('gone.txt'))..writeAsStringSync('original');
    final tab = (await ws.openLocalFile(file.path))!;
    tab.replaceText('edited', cursorOffset: 0);
    file.deleteSync();

    final conflict = await ws.checkExternalConflict(tab);
    expect(conflict, isNotNull);
    expect(conflict!.deleted, isTrue);
    await expectLater(
      ws.saveTab(tab),
      throwsA(isA<ExternalChangeConflict>()),
    );
    expect(await ws.saveTab(tab, force: true), isTrue);
    expect(file.existsSync(), isTrue);
    expect(file.readAsStringSync(), 'edited');
  });

  test('save is crash-safe and creates a .bak backup when enabled', () async {
    await settings.setBackupOnSave(true);
    final file = File(tempPath('backup.txt'))..writeAsStringSync('old');
    final tab = (await ws.openLocalFile(file.path))!;

    tab.replaceText('new', cursorOffset: 0);
    expect(await ws.saveTab(tab), isTrue);
    expect(file.readAsStringSync(), 'new');
    expect(File('${file.path}.bak').readAsStringSync(), 'old');
    expect(File('${file.path}.tmp').existsSync(), isFalse);

    tab.replaceText('newer', cursorOffset: 0);
    expect(await ws.saveTab(tab), isTrue);
    expect(file.readAsStringSync(), 'newer');
    expect(File('${file.path}.bak').readAsStringSync(), 'new');
  });

  test('no .bak backup is created when the setting is off', () async {
    final file = File(tempPath('nobackup.txt'))..writeAsStringSync('old');
    final tab = (await ws.openLocalFile(file.path))!;
    tab.replaceText('new', cursorOffset: 0);
    expect(await ws.saveTab(tab), isTrue);
    expect(File('${file.path}.bak').existsSync(), isFalse);
    expect(File('${file.path}.tmp').existsSync(), isFalse);
  });
}
