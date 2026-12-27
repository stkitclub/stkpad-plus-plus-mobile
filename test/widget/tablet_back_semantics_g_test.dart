import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Tristate;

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
import 'package:stkpad_mobile/features/editor/widgets/tab_bar_strip.dart';
import 'package:stkpad_mobile/features/files/file_browser_screen.dart';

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
  late List<String> popped;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_g_ui_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    SharedPreferences.setMockInitialValues({});
    settings = AppSettingsController(initialLocale: const Locale('en'));
    await settings.loadSaved();
    workspace = WorkspaceController(settings: settings);
    await workspace.initialize(restoreSession: false);
    popped = [];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') popped.add(call.method);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    try {
      workspace.dispose();
      settings.dispose();
    } catch (_) {}
    try {
      tempRoot.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> pumpEditor(
    WidgetTester tester, {
    Size size = const Size(400, 800),
    double scale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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

  Future<void> unmount(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  Future<void> settleIo(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pumpAndSettle();
  }

  PopScope<Object?> popScope(WidgetTester tester) =>
      tester.widget<PopScope<Object?>>(
        find.byWidgetPredicate((w) => w is PopScope),
      );

  testWidgets('tablet width shows the workspace explorer in a second pane',
      (tester) async {
    await pumpEditor(tester, size: const Size(1280, 800));
    await settleIo(tester);
    expect(find.byType(FileBrowserScreen), findsOneWidget);
    expect(find.text('This folder is empty.'), findsOneWidget);
    expect(find.byType(TabBarStrip), findsOneWidget);
    // The embedded pane renders its own header without a Scaffold of its own.
    expect(
      find.descendant(
        of: find.byType(FileBrowserScreen),
        matching: find.text('Workspace Explorer'),
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsWidgets);
    expect(tester.takeException(), isNull);
    await unmount(tester);

    // Narrow phone: explorer stays a pushed route, not a permanent pane.
    await pumpEditor(tester, size: const Size(400, 800));
    expect(find.byType(FileBrowserScreen), findsNothing);
    expect(find.byType(TabBarStrip), findsOneWidget);
    expect(find.byTooltip('Workspace Explorer'), findsOneWidget);

    // Even at large text scale on a tablet the split view must not overflow.
    await unmount(tester);
    await pumpEditor(tester, size: const Size(1280, 800), scale: 2.0);
    await settleIo(tester);
    expect(find.byType(FileBrowserScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('PopScope intercepts back only while tabs have unsaved changes',
      (tester) async {
    await pumpEditor(tester);
    expect(workspace.tabs.any((t) => t.isDirty), isFalse);
    expect(popScope(tester).canPop, isTrue);

    // With a clean workspace the system back gesture is not intercepted.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsNothing);
    // On the root route a clean back gesture exits the app as usual.
    expect(popped, ['SystemNavigator.pop']);
    popped.clear();

    final tab = workspace.tabs.first;
    tab.replaceText('dirty edit', cursorOffset: 0);
    workspace.notifyTabUpdated();
    await tester.pumpAndSettle();
    expect(popScope(tester).canPop, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(find.text('Save all'), findsOneWidget);
    expect(find.text('Discard'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    // Cancel keeps the editor open and the tab dirty.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsNothing);
    expect(popped, isEmpty);
    expect(tab.isDirty, isTrue);
    expect(popScope(tester).canPop, isFalse);

    // Discard closes the app without touching the draft.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(popped, ['SystemNavigator.pop']);
    expect(tab.content, 'dirty edit');
    await unmount(tester);
  });

  testWidgets('Save all from the exit dialog saves the file before leaving',
      (tester) async {
    final file = File('${tempRoot.path}${Platform.pathSeparator}note.txt')
      ..writeAsStringSync('original');
    late EditorTab tab;
    await tester.runAsync(() async {
      tab = (await workspace.openLocalFile(file.path))!;
    });
    await pumpEditor(tester);

    tab.replaceText('saved from dialog', cursorOffset: 0);
    workspace.notifyTabUpdated();
    await tester.pumpAndSettle();
    expect(popScope(tester).canPop, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);

    await tester.tap(find.text('Save all'));
    await settleIo(tester);

    expect(file.readAsStringSync(), 'saved from dialog');
    expect(tab.isDirty, isFalse);
    expect(popped, ['SystemNavigator.pop']);
    await unmount(tester);
  });

  testWidgets('TalkBack semantics label tabs, editor, close and status pills',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpEditor(tester);

    final tab = workspace.tabs.first;
    expect(
      find.bySemanticsLabel(RegExp('^${RegExp.escape(tab.title)}\$')),
      findsWidgets,
    );
    expect(
      find.bySemanticsLabel('Close ${tab.title}'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Edit: ${tab.title}'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('File statistics: Ln 1, Col 1'),
      findsOneWidget,
    );

    // The tab node exposes button/selected flags and taps select the tab.
    final tabNode = tester.getSemantics(
      find.bySemanticsLabel(RegExp('^${RegExp.escape(tab.title)}\$')).first,
    );
    expect(tabNode.flagsCollection.isButton, isTrue);
    expect(tabNode.flagsCollection.isSelected, Tristate.isTrue);

    // Dirtying the active tab updates both the tab label and editor label.
    tab.replaceText('changed', cursorOffset: 0);
    workspace.notifyTabUpdated();
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('${RegExp.escape(tab.title)}, Unsaved')),
      findsOneWidget,
    );

    await unmount(tester);
    semantics.dispose();
  });
}
