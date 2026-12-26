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
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/core/syntax/language_spec.dart';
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

/// Loads English strings synchronously so these widget tests never depend on
/// async asset I/O while settling the editor frame.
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

const String _mixedJson = '{"a": 1, "a": 2, "b": tru, }';
const String _trailingCommaJson = '{"a": 1, }';
const String _twoErrorsJson = '{\n  "a": 1,\n  "b": \n}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late AppSettingsController settings;
  late WorkspaceController workspace;

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_diag_ui_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    SharedPreferences.setMockInitialValues({});
    settings = AppSettingsController(initialLocale: const Locale('en'));
    await settings.loadSaved();
    workspace = WorkspaceController();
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
    expect(find.byType(EditorScreen), findsOneWidget);
  }

  Future<void> openJsonTab(
    WidgetTester tester,
    String content, {
    int cursorOffset = 0,
  }) async {
    final tab = workspace.newTab(
      title: 'test.json',
      language: CodeLanguage.json,
      content: content,
    );
    tab.replaceText(content, cursorOffset: cursorOffset);
    workspace.notifyTabUpdated();
    await tester.pump();
    // Debounce is 250 ms; allow the scan microtask to resolve as well.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  testWidgets('status bar shows error and warning counts and opens problems',
      (tester) async {
    await pumpEditor(tester);
    await openJsonTab(tester, _mixedJson);

    expect(find.text('Errors: 1 · Warnings: 2'), findsOneWidget);
    expect(find.text('Checking…'), findsNothing);

    await tester.tap(find.text('Errors: 1 · Warnings: 2'));
    await tester.pumpAndSettle();

    expect(find.text('Problems'), findsOneWidget);
    expect(find.text('Duplicate key “a”'), findsOneWidget);
    expect(find.text('Invalid literal “tru”'), findsOneWidget);
    expect(find.text('Trailing comma is not allowed in JSON'), findsOneWidget);
    expect(find.textContaining('L1:26 · json.trailingComma'), findsOneWidget);

    // Tapping an item closes the panel and jumps to its offset.
    await tester.tap(find.text('Invalid literal “tru”'));
    await tester.pumpAndSettle();
    expect(workspace.activeTab!.controller.selection.baseOffset, 22);
    await unmount(tester);
  });

  testWidgets('quick fix repairs JSON and undo restores the previous text',
      (tester) async {
    await pumpEditor(tester);
    await openJsonTab(tester, _trailingCommaJson);

    expect(find.text('Warnings: 1'), findsOneWidget);

    await tester.tap(find.text('Warnings: 1'));
    await tester.pumpAndSettle();
    expect(find.text('Trailing comma is not allowed in JSON'), findsOneWidget);

    await tester.tap(find.text('Fix'));
    await tester.pump();
    final tab = workspace.activeTab!;
    expect(tab.content, '{"a": 1 }');
    expect(tab.isDirty, isTrue);
    expect(find.text('Problem fixed'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Warnings: 1'), findsNothing);
    expect(find.textContaining('Errors:'), findsNothing);

    tab.undo();
    workspace.notifyTabUpdated();
    await tester.pump();
    expect(tab.content, _trailingCommaJson);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Warnings: 1'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('F8 and Shift+F8 cycle through problems', (tester) async {
    await pumpEditor(tester);
    await openJsonTab(tester, _twoErrorsJson, cursorOffset: 0);
    expect(find.text('Errors: 2'), findsOneWidget);

    final tab = workspace.activeTab!;
    await tester.showKeyboard(find.byType(TextField).first);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, isNotNull);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.f8);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.f8);
    await tester.pumpAndSettle();
    expect(tab.controller.selection.baseOffset, 20);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.f8);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.f8);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(tab.controller.selection.baseOffset, 0);
    await unmount(tester);
  });

  testWidgets('typing clears stale markers immediately, then re-checks',
      (tester) async {
    await pumpEditor(tester);
    await openJsonTab(tester, _mixedJson);
    expect(find.text('Errors: 1 · Warnings: 2'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '{"ok": true}');
    await tester.pump();
    expect(find.text('Errors: 1 · Warnings: 2'), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.textContaining('Errors:'), findsNothing);
    expect(find.textContaining('Warnings:'), findsNothing);

    await tester.enterText(find.byType(TextField).first, _trailingCommaJson);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Warnings: 1'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('disabling live lint removes status markers and re-enabling restores',
      (tester) async {
    await pumpEditor(tester);
    await openJsonTab(tester, _trailingCommaJson);
    expect(find.text('Warnings: 1'), findsOneWidget);

    await settings.setLintEnabled(false);
    await tester.pumpAndSettle();
    expect(find.text('Warnings: 1'), findsNothing);
    expect(find.text('Checking…'), findsNothing);

    await settings.setLintEnabled(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Warnings: 1'), findsOneWidget);

    // A language without a scanner reports that clearly in the panel.
    final pyTab = workspace.newTab(
      title: 'plain.txt',
      language: CodeLanguage.plainText,
      content: 'hello',
    );
    expect(pyTab.language, CodeLanguage.plainText);
    workspace.notifyTabUpdated();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Warnings: 1'), findsNothing);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Problems'));
    await tester.pumpAndSettle();
    expect(find.text('No syntax checker for this language'), findsOneWidget);
    await unmount(tester);
  });
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}
