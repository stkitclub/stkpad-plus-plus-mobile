import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/l10n/app_localizations.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/core/theme/app_themes.dart';
import 'package:stkpad_mobile/features/search/find_replace_sheet.dart';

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
  late WorkspaceController workspace;

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_find_a3_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    SharedPreferences.setMockInitialValues({});
    workspace = WorkspaceController();
    await workspace.initialize(restoreSession: false);
  });

  tearDown(() {
    try {
      workspace.dispose();
    } catch (_) {}
    try {
      tempRoot.deleteSync(recursive: true);
    } catch (_) {}
  });

  Widget harness({
    Future<String?> Function()? pickFolder,
    void Function(int tabIndex, int start, int end)? onJump,
  }) {
    return MaterialApp(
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
      home: Scaffold(
        body: FindReplaceSheet(
          workspace: workspace,
          onJumpToMatch: onJump ?? (_, __, ___) {},
          pickFolder: pickFolder,
        ),
      ),
    );
  }

  testWidgets('in-selection scope searches and replaces only inside selection',
      (tester) async {
    final tab = workspace.newTab(
      title: 'test.txt',
      content: 'foo bar foo\nfoo baz foo\n',
    );
    tab.controller.selection =
        const TextSelection(baseOffset: 0, extentOffset: 12);
    await tester.pumpWidget(harness());

    await tester.enterText(find.byType(TextField).at(0), 'foo');
    await tester.tap(find.text('In selection'));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('2 matches found'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), 'X');
    await tester.tap(find.text('Replace all'));
    await tester.pumpAndSettle();
    expect(tab.content, 'X bar X\nfoo baz foo\n');
    expect(find.text('Replaced 2 occurrences'), findsOneWidget);

    // Collapsed selection shows the no-selection hint instead of matching.
    tab.controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.enterText(find.byType(TextField).at(0), 'bar');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Select text to search in selection'), findsOneWidget);
  });

  testWidgets('regex preview shows live match count and error text',
      (tester) async {
    workspace.newTab(title: 'test.txt', content: 'foo foo\nfood\n');
    await tester.pumpWidget(harness());

    await tester.tap(find.text('Regular expression (Regex)'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(0), '[');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.textContaining('Invalid regular expression:'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'f(o+)');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('3 matches found'), findsOneWidget);
  });

  testWidgets('folder scope searches files and opens matches', (tester) async {
    final folder =
        Directory('${tempRoot.path}${Platform.pathSeparator}project')
          ..createSync(recursive: true);
    File('${folder.path}${Platform.pathSeparator}a.txt')
        .writeAsStringSync('needle one\n');
    final sub = Directory('${folder.path}${Platform.pathSeparator}sub')
      ..createSync();
    File('${sub.path}${Platform.pathSeparator}b.txt')
        .writeAsStringSync('x\nneedle two\n');

    final jumps = <(int, int, int)>[];
    await tester.pumpWidget(
      harness(
        pickFolder: () async => folder.path,
        onJump: (tabIndex, start, end) => jumps.add((tabIndex, start, end)),
      ),
    );

    await tester.tap(find.text('Folder'));
    await tester.pumpAndSettle();
    expect(find.text('Folder: project'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'needle');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('2 matches found'), findsOneWidget);

    // Replace actions are disabled while searching a folder.
    final replaceAll = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Replace all'),
    );
    expect(replaceAll.onPressed, isNull);

    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Next'));
      for (var i = 0; i < 50 && jumps.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(jumps, isNotEmpty);
    final jump = jumps.first;
    final opened = workspace.tabs[jump.$1];
    expect(opened.filePath, isNotNull);
    expect(opened.content.substring(jump.$2, jump.$3), 'needle');
    expect(opened.title, 'b.txt');
  });
}
