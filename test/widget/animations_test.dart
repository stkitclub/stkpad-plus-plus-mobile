import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/l10n/app_localizations.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/core/theme/app_page_transitions.dart';
import 'package:stkpad_mobile/core/theme/app_themes.dart';
import 'package:stkpad_mobile/features/editor/editor_screen.dart';
import 'package:stkpad_mobile/features/splash/app_root.dart';
import 'package:stkpad_mobile/features/splash/splash_screen.dart';
import 'package:stkpad_mobile/main.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

/// Loads English strings synchronously from disk so the reduced-motion widget
/// test never depends on async asset I/O while settling the splash timer.
class _SyncL10nDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _SyncL10nDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en';

  @override
  Future<AppLocalizations> load(Locale locale) {
    final decoded = json.decode(
      File('assets/l10n/en.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final flat = <String, dynamic>{};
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
    final strings = flat.map((k, v) => MapEntry(k, v.toString()));
    return SynchronousFuture(AppLocalizations(locale, strings, strings));
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) =>
      false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_anim_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    try {
      tempRoot.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('every theme uses the animated page transition builder', () {
    for (final id in AppThemeId.values) {
      final theme = AppThemes.build(id);
      expect(
        theme.pageTransitionsTheme.builders[TargetPlatform.android],
        isA<AppPageTransitionsBuilder>(),
        reason: id.name,
      );
      expect(
        theme.pageTransitionsTheme.builders[TargetPlatform.iOS],
        isA<AppPageTransitionsBuilder>(),
        reason: id.name,
      );
    }
  });

  testWidgets('splash plays once, shows version, then reveals the editor',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = AppSettingsController();
    await settings.loadSaved();
    final workspace = WorkspaceController();
    await workspace.initialize(restoreSession: false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppSettingsController>.value(value: settings),
          ChangeNotifierProvider<WorkspaceController>.value(value: workspace),
        ],
        child: const STKPadApp(),
      ),
    );

    await tester.pump();

    // After localizations load: the animated splash is on screen, not the editor.
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(AppRoot), findsOneWidget);
    expect(find.text('v1.0.0'), findsOneWidget);
    expect(find.byType(EditorScreen), findsNothing);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeAnimationDuration, const Duration(milliseconds: 360));

    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(EditorScreen), findsNothing);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byType(EditorScreen), findsOneWidget);
    expect(find.textContaining('Ln 1, Col 1'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    workspace.dispose();
    settings.dispose();
  });

  testWidgets('reduced-motion users skip the splash animation',
      (tester) async {
    var finished = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          _SyncL10nDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: SplashScreen(
          onFinished: () => finished = true,
        ),
      ),
    );
    // Pump a couple of frames so the async localizations delegate resolves and
    // the SplashScreen actually mounts before settling the splash timers.
    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(finished, isTrue);
  });

  testWidgets('route push uses a fade transition', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.build(AppThemeId.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(
                      body: Center(child: Text('second')),
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    // Mid-transition: the destination is fading/sliding in.
    expect(find.byType(FadeTransition), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
  });
}
