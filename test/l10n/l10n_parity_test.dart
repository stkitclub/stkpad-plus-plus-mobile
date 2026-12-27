import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/constants/app_brand.dart';
import 'package:stkpad_mobile/core/snippets/code_snippets.dart';
import 'package:stkpad_mobile/core/syntax/language_spec.dart';

Map<String, String> _flatten(Map<String, dynamic> source, [String prefix = '']) {
  final out = <String, String>{};
  source.forEach((key, value) {
    final path = prefix.isEmpty ? key : '$prefix.$key';
    if (value is Map<String, dynamic>) {
      out.addAll(_flatten(value, path));
    } else {
      out[path] = value.toString();
    }
  });
  return out;
}

Set<String> _placeholders(String value) =>
    RegExp(r'\{([A-Za-z0-9_]+)\}').allMatches(value).map((m) => m.group(1)!).toSet();

void main() {
  group('Localization files', () {
    late Map<String, Map<String, String>> locales;

    setUpAll(() {
      locales = {};
      for (final lang in AppBrand.supportedLocales) {
        final file = File('assets/l10n/$lang.json');
        expect(file.existsSync(), isTrue, reason: 'missing ${file.path}');
        final decoded = json.decode(file.readAsStringSync()) as Map<String, dynamic>;
        locales[lang] = _flatten(decoded);
      }
    });

    test('localization files are valid UTF-8 without a BOM', () {
      for (final lang in AppBrand.supportedLocales) {
        final bytes = File('assets/l10n/$lang.json').readAsBytesSync();
        final hasBom = bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF;
        expect(hasBom, isFalse, reason: '$lang.json starts with a UTF-8 BOM');
        expect(
          () => utf8.decode(bytes),
          returnsNormally,
          reason: '$lang.json is not valid UTF-8',
        );
      }
    });

    test('every supported locale has exactly one localization file', () {
      final files = Directory('assets/l10n')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .map((f) => f.uri.pathSegments.last.replaceAll('.json', ''))
          .toSet();
      expect(files, AppBrand.supportedLocales.toSet());
    });

    test('all four locales have identical keys and non-empty values', () {
      final english = locales['en']!;
      expect(english, isNotEmpty);
      for (final lang in AppBrand.supportedLocales) {
        final map = locales[lang]!;
        expect(map.keys.toSet(), english.keys.toSet(), reason: 'key mismatch in $lang');
        for (final entry in map.entries) {
          expect(entry.value.trim(), isNotEmpty, reason: '$lang: ${entry.key} is empty');
        }
      }
    });

    test('placeholders match the English string for every key', () {
      final english = locales['en']!;
      for (final lang in AppBrand.supportedLocales) {
        final map = locales[lang]!;
        for (final key in english.keys) {
          expect(
            _placeholders(map[key]!),
            _placeholders(english[key]!),
            reason: '$lang/$key placeholder mismatch',
          );
        }
      }
    });

    test('every literal tr() key used in lib exists in English', () {
      final englishKeys = locales['en']!.keys.toSet();
      final trPattern = RegExp(r"""\btr\(\s*['"]([A-Za-z0-9_.]+)['"]""");
      final missing = <String>{};
      var checked = 0;
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = entity.readAsStringSync();
        for (final match in trPattern.allMatches(source)) {
          final key = match.group(1)!;
          checked++;
          if (!englishKeys.contains(key)) missing.add('${entity.path}: $key');
        }
      }
      expect(checked, greaterThan(50));
      expect(missing, isEmpty, reason: 'Missing l10n keys: ${missing.join(', ')}');
    });

    test('encoding and language enum keys are localized', () {
      final englishKeys = locales['en']!.keys.toSet();
      for (final lang in CodeLanguage.values) {
        expect(englishKeys, contains(lang.l10nKey));
      }
      for (final enc in ['utf8', 'utf8Bom', 'utf16le', 'utf16be', 'utf32le',
        'utf32be', 'iso8859_1', 'windows1251', 'windows1254']) {
        expect(englishKeys, contains('encodings.$enc'));
      }
    });

    test('brand strings are platform-neutral and never say Mobile', () {
      final mobileWord = RegExp(r'mobile|mobil|мобил', caseSensitive: false);
      for (final lang in AppBrand.supportedLocales) {
        final map = locales[lang]!;
        expect(map['app.name'], 'STKPad++', reason: lang);
        for (final entry in map.entries) {
          expect(
            mobileWord.hasMatch(entry.value),
            isFalse,
            reason: '$lang/${entry.key} still mentions mobile: ${entry.value}',
          );
        }
      }
    });
  });

  group('CodeSnippets', () {
    test('every non-plain language has a non-empty template', () {
      for (final lang in CodeLanguage.values) {
        final template = CodeSnippets.templateFor(lang);
        if (lang == CodeLanguage.plainText) {
          expect(template, isEmpty);
        } else {
          expect(template.trim(), isNotEmpty, reason: lang.name);
        }
      }
    });

    test('JSON template is valid JSON and uses the app version', () {
      final template = CodeSnippets.templateFor(CodeLanguage.json);
      final decoded = json.decode(template) as Map<String, dynamic>;
      expect(decoded['app'], 'STKPad++');
      expect(decoded['version'], AppBrand.appVersion);
    });

    test('no starter template carries the old Mobile brand', () {
      for (final lang in CodeLanguage.values) {
        expect(
          CodeSnippets.templateFor(lang).toLowerCase(),
          isNot(contains('mobile')),
          reason: lang.name,
        );
      }
    });

    test('brand metadata is internally consistent', () {
      expect(AppBrand.appVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')));
      expect(AppBrand.buildNumber, greaterThan(0));
      expect(AppBrand.supportedLocales, containsAll(['az', 'tr', 'en', 'ru']));
      expect(AppBrand.languageDisplayName('az'), 'Azərbaycan');
      expect(AppBrand.languageDisplayName('xx'), 'XX');
    });

    test('pubspec version matches AppBrand.appVersion and build number', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match =
          RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$', multiLine: true)
              .firstMatch(pubspec);
      expect(match, isNotNull, reason: 'pubspec version must use X.Y.Z+N');
      expect(match!.group(1), AppBrand.appVersion);
      expect(int.parse(match.group(2)!), AppBrand.buildNumber);
      expect(AppBrand.appVersion, '1.2.0');
    });
  });
}
