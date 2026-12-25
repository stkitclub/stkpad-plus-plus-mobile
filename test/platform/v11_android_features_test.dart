import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';
import 'package:stkpad_mobile/core/models/toolbar_custom_symbol.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Android v1.1 edge-to-edge', () {
    test('native activity draws behind transparent system bars', () {
      final activity = File(
        'android_overlay/app/src/main/kotlin/az/edu/adnsu/stk/itclub/'
        'stkpad_mobile/MainActivity.kt',
      ).readAsStringSync();
      expect(activity, contains('WindowCompat.setDecorFitsSystemWindows(window, false)'));
      expect(activity, contains('Color.TRANSPARENT'));
      expect(activity, contains('isNavigationBarContrastEnforced = false'));

      final main = File('lib/main.dart').readAsStringSync();
      expect(main, contains('SystemUiMode.edgeToEdge'));
    });

    test('top-level screens keep their content clear of system insets', () {
      for (final path in [
        'lib/features/editor/editor_screen.dart',
        'lib/features/settings/settings_screen.dart',
        'lib/features/files/file_browser_screen.dart',
        'lib/features/preview/preview_screen.dart',
        'lib/features/diff/diff_screen.dart',
        'lib/features/permissions/storage_permissions_screen.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source, contains('SafeArea('), reason: '$path should use SafeArea');
      }
    });
  });

  group('STKPad++ brand v1.1', () {
    test('launcher label and localization use the STKPad++ brand', () {
      final en = File('assets/l10n/en.json').readAsStringSync();
      expect(en, contains('"name": "STKPad++"'));
      expect(en, isNot(contains('"name": "STKPad++ Mobile"')));

      for (final path in [
        'scripts/prepare_android.sh',
        '.github/workflows/build-apk.yml',
      ]) {
        final text = File(path).readAsStringSync();
        expect(text, contains('android:label="STKPad++"'), reason: path);
      }
    });
  });

  group('AppSettingsController custom symbols', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('validates, adds, de-duplicates and persists custom symbols', () async {
      final controller = AppSettingsController();
      expect(
        AppSettingsController.validateCustomSymbol(
          '   ',
          toolbarSymbols: controller.toolbarSymbols,
          customSymbols: controller.customSymbols,
        ),
        'required',
      );
      expect(
        AppSettingsController.validateCustomSymbol(
          '12345',
          toolbarSymbols: controller.toolbarSymbols,
          customSymbols: controller.customSymbols,
        ),
        'tooLong',
      );
      expect(
        AppSettingsController.validateCustomSymbol(
          '(',
          toolbarSymbols: controller.toolbarSymbols,
          customSymbols: controller.customSymbols,
        ),
        'exists',
      );

      const entry = ToolbarCustomSymbol(
        symbol: '=>',
        name: 'Fat arrow',
        category: ToolbarSymbolCategory.operators,
      );
      expect(await controller.addCustomToolbarSymbol(entry), isTrue);
      expect(await controller.addCustomToolbarSymbol(entry), isFalse);
      expect(controller.customSymbols, [entry]);

      final reloaded = AppSettingsController();
      await reloaded.loadSaved();
      expect(reloaded.customSymbols, [entry]);

      await reloaded.removeCustomToolbarSymbol('=>');
      expect(reloaded.customSymbols, isEmpty);
    });
  });
}
