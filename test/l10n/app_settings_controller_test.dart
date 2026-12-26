import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSettingsController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('snapTabSize maps arbitrary values to allowed options', () {
      expect(AppSettingsController.allowedTabSizes, [2, 4, 8]);
      expect(AppSettingsController.snapTabSize(1), 2);
      expect(AppSettingsController.snapTabSize(3), 2);
      expect(AppSettingsController.snapTabSize(4), 4);
      expect(AppSettingsController.snapTabSize(6), 4);
      expect(AppSettingsController.snapTabSize(7), 8);
      expect(AppSettingsController.snapTabSize(99), 8);
    });

    test('loadSaved clamps corrupt or out-of-range preferences', () async {
      SharedPreferences.setMockInitialValues({
        'stkpad_locale': 'xx',
        'stkpad_theme': 'unknown-theme',
        'stkpad_font_size': 500.0,
        'stkpad_tab_size': 7,
        'stkpad_toolbar_symbols': <String>[],
      });
      final settings = AppSettingsController();
      await settings.loadSaved();
      expect(settings.locale.languageCode, 'az');
      expect(settings.fontSize, 28.0);
      expect(settings.tabSize, 8);
      expect(settings.toolbarSymbols, AppSettingsController.defaultToolbarSymbols);
    });

    test('loadSaved ignores wrong preference types and keeps defaults', () async {
      SharedPreferences.setMockInitialValues({
        'stkpad_font_size': 'huge',
        'stkpad_tab_size': 'four',
      });
      final settings = AppSettingsController();
      await settings.loadSaved();
      expect(settings.fontSize, 14.0);
      expect(settings.tabSize, 4);
    });

    test('setters clamp, snap, skip no-ops and persist', () async {
      final settings = AppSettingsController();
      var notifications = 0;
      settings.addListener(() => notifications++);

      await settings.setFontSize(1);
      expect(settings.fontSize, 10.0);
      await settings.setFontSize(5);
      expect(settings.fontSize, 10.0);
      expect(notifications, 1);

      await settings.setTabSize(6);
      expect(settings.tabSize, 4);
      await settings.setTabSize(7);
      expect(settings.tabSize, 8);
      await settings.setTabSize(7);
      expect(settings.tabSize, 8);

      await settings.setLocale('tr');
      expect(settings.locale.languageCode, 'tr');
      await settings.setLocale('xx');
      expect(settings.locale.languageCode, 'tr');

      await settings.setUseSpaces(false);
      expect(settings.useSpaces, isFalse);
      await settings.setAutoIndent(false);
      expect(settings.autoIndent, isFalse);
      await settings.setAutoClosePairs(false);
      expect(settings.autoClosePairs, isFalse);
      await settings.setShowLineNumbers(false);
      expect(settings.showLineNumbers, isFalse);
      await settings.setPinchZoom(false);
      expect(settings.pinchZoom, isFalse);
      await settings.setHapticFeedback(false);
      expect(settings.hapticFeedback, isFalse);
      await settings.setRestoreSession(false);
      expect(settings.restoreSession, isFalse);
      await settings.setShowKeyboardToolbar(false);
      expect(settings.showKeyboardToolbar, isFalse);
      await settings.setLintEnabled(false);
      expect(settings.lintEnabled, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('stkpad_locale'), 'tr');
      expect(prefs.getInt('stkpad_tab_size'), 8);
      expect(prefs.getBool('stkpad_use_spaces'), isFalse);
      expect(prefs.getBool('stkpad_lint_enabled'), isFalse);
      settings.dispose();
    });

    test('loadSaved restores the live lint preference', () async {
      SharedPreferences.setMockInitialValues({'stkpad_lint_enabled': false});
      final settings = AppSettingsController();
      expect(settings.lintEnabled, isTrue);
      await settings.loadSaved();
      expect(settings.lintEnabled, isFalse);
      settings.dispose();
    });

    test('toolbar symbols can be set, reset and reject empty lists', () async {
      final settings = AppSettingsController();
      await settings.setToolbarSymbols(['{', '}']);
      expect(settings.toolbarSymbols, ['{', '}']);
      await settings.setToolbarSymbols([]);
      expect(settings.toolbarSymbols, ['{', '}']);
      await settings.resetToolbarSymbols();
      expect(settings.toolbarSymbols, AppSettingsController.defaultToolbarSymbols);
      settings.dispose();
    });

    test('setFontSize debounces persistence', () async {
      final settings = AppSettingsController();
      await settings.setFontSize(16);
      await settings.setFontSize(18);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('stkpad_font_size'), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(prefs.getDouble('stkpad_font_size'), 18);
      settings.dispose();
    });
  });
}
