import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/constants/app_brand.dart';
import 'package:stkpad_mobile/core/l10n/app_localizations.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/core/theme/app_themes.dart';
import 'package:stkpad_mobile/features/editor/editor_screen.dart';
import 'package:stkpad_mobile/features/settings/settings_screen.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

/// Loads the requested locale synchronously from disk so the matrix test never
/// depends on async asset I/O while settling animations.
class _SyncLocaleDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _SyncLocaleDelegate(this.languageCode);
  final String languageCode;

  @override
  bool isSupported(Locale locale) => locale.languageCode == languageCode;

  @override
  Future<AppLocalizations> load(Locale locale) {
    final decoded =
        json.decode(File('assets/l10n/$languageCode.json').readAsStringSync())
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

const _sizes = <Size>[
  Size(360, 800),
  Size(800, 1280),
  Size(1280, 800),
];
const _scales = <double>[1.0, 1.5, 2.0];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late AppSettingsController settings;
  late WorkspaceController workspace;

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_matrix_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    try {
      tempRoot.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> configureView(WidgetTester tester, Size size, double scale) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Widget wrapApp({
    required String lang,
    required Widget home,
    Key? homeKey,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppSettingsController>.value(value: settings),
        ChangeNotifierProvider<WorkspaceController>.value(value: workspace),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppThemes.build(AppThemeId.dark),
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          _SyncLocaleDelegate(lang),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: homeKey == null ? home : KeyedSubtree(key: homeKey, child: home),
      ),
    );
  }

  Future<void> prepare(WidgetTester tester, String lang) async {
    settings = AppSettingsController(initialLocale: Locale(lang));
    await settings.loadSaved();
    workspace = WorkspaceController(settings: settings);
    await workspace.initialize(restoreSession: false);
  }

  Future<void> teardownTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    workspace.dispose();
    settings.dispose();
  }

  for (final lang in AppBrand.supportedLocales) {
    for (final size in _sizes) {
      for (final scale in _scales) {
        final label =
            '$lang · ${size.width.toInt()}x${size.height.toInt()} · x$scale';

        testWidgets('editor renders without overflow [$label]', (tester) async {
          await configureView(tester, size, scale);
          await prepare(tester, lang);
          await tester.pumpWidget(
            wrapApp(lang: lang, home: const EditorScreen()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(EditorScreen), findsOneWidget);
          expect(find.textContaining('Ln 1, Col 1'), findsOneWidget);

          // The primary app menu must open cleanly at every size/scale.
          final menuButton = find.byType(PopupMenuButton<String>);
          if (menuButton.evaluate().isNotEmpty) {
            await tester.tap(menuButton.first);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.byType(PopupMenuItem<String>), findsWidgets);
            await tester.tapAt(const Offset(2, 2));
            await tester.pumpAndSettle();
          }

          await teardownTree(tester);
        });
      }
    }

    testWidgets('settings renders without overflow at narrow x2 [$lang]',
        (tester) async {
      await configureView(tester, const Size(360, 800), 2.0);
      await prepare(tester, lang);
      await tester.pumpWidget(
        wrapApp(lang: lang, home: const SettingsScreen()),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SettingsScreen), findsOneWidget);
      final flat = _loadFlat(lang);
      expect(find.text(flat['settings.title']!), findsWidgets);

      // Fling to the bottom so every lazily built settings tile lays out.
      for (var i = 0; i < 8; i++) {
        await tester.fling(
          find.byType(ListView).first,
          const Offset(0, -1200),
          2500,
        );
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);

      await teardownTree(tester);
    });
  }
}

Map<String, String> _loadFlat(String lang) {
  final decoded =
      json.decode(File('assets/l10n/$lang.json').readAsStringSync())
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
  return flat;
}
