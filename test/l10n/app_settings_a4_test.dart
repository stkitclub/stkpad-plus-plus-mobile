import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/encoding/text_encodings.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('A4 defaults and persistence for format-on-save, EOL and encoding',
      () async {
    final settings = AppSettingsController();
    expect(settings.formatOnSave, isFalse);
    expect(settings.defaultLineEnding, 'LF');
    expect(settings.defaultEncoding, AppEncoding.utf8);

    var notifications = 0;
    settings.addListener(() => notifications++);
    await settings.setFormatOnSave(true);
    await settings.setFormatOnSave(true);
    await settings.setDefaultLineEnding('CRLF');
    await settings.setDefaultLineEnding('CR');
    await settings.setDefaultEncoding(AppEncoding.windows1251);
    await settings.setDefaultEncoding(AppEncoding.windows1251);
    expect(notifications, 3);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('stkpad_format_on_save'), isTrue);
    expect(prefs.getString('stkpad_default_line_ending'), 'CRLF');
    expect(prefs.getString('stkpad_default_encoding'), 'windows1251');

    final restored = AppSettingsController();
    await restored.loadSaved();
    expect(restored.formatOnSave, isTrue);
    expect(restored.defaultLineEnding, 'CRLF');
    expect(restored.defaultEncoding, AppEncoding.windows1251);
    settings.dispose();
    restored.dispose();
  });

  test('A4 loadSaved sanitizes unknown EOL and encoding values', () async {
    SharedPreferences.setMockInitialValues({
      'stkpad_default_line_ending': 'CR',
      'stkpad_default_encoding': 'ebcdic',
      'stkpad_format_on_save': 'yes',
    });
    final settings = AppSettingsController();
    await settings.loadSaved();
    expect(settings.defaultLineEnding, 'LF');
    expect(settings.defaultEncoding, AppEncoding.utf8);
    expect(settings.formatOnSave, isFalse);
    settings.dispose();
  });
}
