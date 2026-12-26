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
    tempRoot = Directory.systemTemp.createTempSync('stkpad_a2_ui_test_');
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

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  EditorTab addTab(
    String content, {
    CodeLanguage language = CodeLanguage.plainText,
    int cursorOffset = 0,
  }) {
    final tab = workspace.newTab(
      title: 'test.txt',
      language: language,
      content: content,
    );
    tab.replaceText(content, cursorOffset: cursorOffset);
    workspace.notifyTabUpdated();
    return tab;
  }

  Future<void> tapMenuItem(WidgetTester tester, String label) async {
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    final item = find.text(label);
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  testWidgets('outline sheet uses localized header and empty state',
      (tester) async {
    await pumpEditor(tester);
    final tab = addTab(
      'def alpha():\n    pass\n\nclass Beta:\n    def gamma(self):\n        pass\n',
      language: CodeLanguage.python,
    );
    await tester.pump();

    await tester.showKeyboard(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyO);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyO);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.text('Outline — 3 symbols'), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
    expect(find.text('gamma'), findsOneWidget);

    await tester.tap(find.text('gamma'));
    await tester.pumpAndSettle();
    // Outline jumps to the line start offset of the selected symbol.
    final gammaLine = tab.content.indexOf('    def gamma');
    expect(tab.controller.selection.baseOffset, gammaLine);

    // Empty outline shows the localized empty message.
    tab.replaceText('', cursorOffset: 0);
    tab.setLanguage(CodeLanguage.plainText);
    workspace.notifyTabUpdated();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyO);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyO);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.text('Outline — 0 symbols'), findsOneWidget);
    expect(find.text('No symbols found'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('editor menu duplicates, deletes and moves lines and toggles bookmarks',
      (tester) async {
    await pumpEditor(tester);
    final tab = addTab('aaa\nbbb\nccc\n', cursorOffset: 4);
    await tester.pump();

    await tapMenuItem(tester, 'Move line down');
    expect(tab.content, 'aaa\nccc\nbbb\n');

    tab.controller.selection = TextSelection.collapsed(
      offset: tab.content.indexOf('bbb'),
    );
    await tester.pump();
    await tapMenuItem(tester, 'Move line up');
    expect(tab.content, 'aaa\nbbb\nccc\n');

    tab.controller.selection = TextSelection.collapsed(
      offset: tab.content.indexOf('bbb'),
    );
    await tester.pump();
    await tapMenuItem(tester, 'Duplicate line');
    expect(tab.content, 'aaa\nbbb\nbbb\nccc\n');

    tab.controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.pump();
    await tapMenuItem(tester, 'Delete line');
    expect(tab.content, 'bbb\nbbb\nccc\n');

    await tapMenuItem(tester, 'Bookmark line');
    expect(tab.bookmarks, {1});
    expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);

    tab.controller.selection = TextSelection.collapsed(
      offset: tab.content.indexOf('ccc'),
    );
    await tester.pump();
    await tapMenuItem(tester, 'Bookmark line');
    expect(tab.bookmarks, {1, 3});

    tab.controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.pump();
    await tapMenuItem(tester, 'Next bookmark');
    expect(tab.currentLine1Based, 3);
    await tapMenuItem(tester, 'Previous bookmark');
    expect(tab.currentLine1Based, 1);

    await unmount(tester);
  });
}
