import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/encoding/text_encodings.dart';
import 'package:stkpad_mobile/core/l10n/app_localizations.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';
import 'package:stkpad_mobile/core/theme/app_themes.dart';
import 'package:stkpad_mobile/features/settings/settings_screen.dart';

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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('settings toggles format on save and picks default EOL/encoding',
      (tester) async {
    final settings = AppSettingsController();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppSettingsController>.value(
        value: settings,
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
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Format on save'),
      200,
      scrollable: list,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Format on save'));
    await tester.pumpAndSettle();
    expect(settings.formatOnSave, isTrue);

    await tester.scrollUntilVisible(
      find.text('Default line ending'),
      150,
      scrollable: list,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(r'LF (Unix, \n)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(r'CRLF (Windows, \r\n)').last);
    await tester.pumpAndSettle();
    expect(settings.defaultLineEnding, 'CRLF');

    await tester.scrollUntilVisible(
      find.text('Default encoding'),
      150,
      scrollable: list,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('UTF-8').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('UTF-8 (with BOM)').last);
    await tester.pumpAndSettle();
    expect(settings.defaultEncoding, AppEncoding.utf8Bom);

    await tester.scrollUntilVisible(
      find.text('Create .bak backup on save'),
      150,
      scrollable: list,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(SwitchListTile, 'Create .bak backup on save'),
    );
    await tester.pumpAndSettle();
    expect(settings.backupOnSave, isTrue);

    settings.dispose();
  });
}
