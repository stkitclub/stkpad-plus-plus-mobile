import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/l10n/app_localizations.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';
import 'package:stkpad_mobile/core/models/editor_tab.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/core/theme/app_themes.dart';
import 'package:stkpad_mobile/features/editor/editor_screen.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

class _SyncEnL10nDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _SyncEnL10nDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en';

  @override
  Future<AppLocalizations> load(Locale locale) {
    final decoded =
        json.decode(File('assets/l10n/en.json').readAsStringSync())
            as Map<String, dynamic>;
    final flat = <String, String>{};
    void flatten(Map<String, dynamic> source, String prefix) {
      source.forEach((key, value) {
        final path = prefix.isEmpty ? key : '$prefix.$key';
        if (value is Map<String, dynamic>) {
          flatten(value, path);
        } else {
          flat[path] = value.toString();
        }
      });
    }

    flatten(decoded, '');
    return SynchronousFuture(AppLocalizations(locale, flat, flat));
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) =>
      false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late AppSettingsController settings;
  late WorkspaceController workspace;

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_b_ui_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    SharedPreferences.setMockInitialValues({});
    settings = AppSettingsController(initialLocale: const Locale('en'));
    await settings.loadSaved();
    workspace = WorkspaceController(settings: settings);
    await workspace.initialize(restoreSession: false);
  });

  tearDown(() {
    try {
      workspace.dispose();
      settings.dispose();
    } catch (_) {}
    try {
      tempRoot.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> pumpEditor(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppSettingsController>.value(value: settings),
          ChangeNotifierProvider<WorkspaceController>.value(value: workspace),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppThemes.build(AppThemeId.dark),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            _SyncEnL10nDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const EditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pressCtrlS(WidgetTester tester) async {
    await tester.showKeyboard(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('startup prompts to restore or discard unsaved drafts',
      (tester) async {
    final draft = workspace.newTab(title: 'draft.txt', content: 'start');
    draft.replaceText('recovered draft body', cursorOffset: 0);
    await workspace.persistSession(immediate: true);
    workspace.dispose();
    workspace = WorkspaceController(settings: settings);
    await workspace.initialize(restoreSession: false);
    expect(workspace.pendingRecoveryDrafts, hasLength(1));

    await pumpEditor(tester);
    expect(find.text('Restore unsaved drafts'), findsOneWidget);
    expect(
      find.textContaining('1 unsaved draft(s) were recovered'),
      findsOneWidget,
    );

    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    final restored =
        workspace.tabs.where((t) => t.title == 'draft.txt').toList();
    expect(restored, hasLength(1));
    expect(restored.single.content, 'recovered draft body');
    expect(workspace.pendingRecoveryDrafts, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  Future<void> settleIo(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
    }
    await tester.pumpAndSettle();
  }

  testWidgets('saving after an external change shows the conflict dialog',
      (tester) async {
    final file = File('${tempRoot.path}${Platform.pathSeparator}doc.txt')
      ..writeAsStringSync('original');
    late EditorTab tab;
    await tester.runAsync(() async {
      tab = (await workspace.openLocalFile(file.path))!;
    });
    await pumpEditor(tester);

    tab.replaceText('local version', cursorOffset: 0);
    workspace.notifyTabUpdated();
    await tester.pump();
    file.writeAsStringSync('external version');

    await pressCtrlS(tester);
    await settleIo(tester);
    expect(find.text('File changed on disk'), findsOneWidget);

    await tester.tap(find.text('Reload from disk'));
    await settleIo(tester);
    expect(tab.content, 'external version');
    expect(tab.isDirty, isFalse);
    expect(file.readAsStringSync(), 'external version');

    // Second conflict: overwrite with the local version.
    tab.replaceText('local second', cursorOffset: 0);
    workspace.notifyTabUpdated();
    await tester.pump();
    file.writeAsStringSync('external second');
    await pressCtrlS(tester);
    await settleIo(tester);
    expect(find.text('File changed on disk'), findsOneWidget);
    await tester.tap(find.text('Overwrite'));
    await settleIo(tester);
    expect(file.readAsStringSync(), 'local second');
    expect(tab.isDirty, isFalse);

    // Drain the debounced session timer and any snackbar timer.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
