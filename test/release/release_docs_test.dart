import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stkpad_mobile/core/constants/app_brand.dart';

String _read(String path) => File(path).readAsStringSync();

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

/// Direct runtime dependencies declared in pubspec.yaml (under `dependencies:`).
List<String> _declaredDependencies(String pubspec) {
  final lines = const LineSplitter().convert(pubspec);
  final deps = <String>[];
  var inDependencies = false;
  for (final raw in lines) {
    if (raw.startsWith('dependencies:')) {
      inDependencies = true;
      continue;
    }
    if (inDependencies) {
      if (raw.isNotEmpty && !raw.startsWith(' ')) break;
      final match = RegExp(r'^  ([a-z0-9_]+):').firstMatch(raw);
      if (match != null) deps.add(match.group(1)!);
    }
  }
  return deps;
}

void main() {
  group('Release and legal readiness', () {
    const requiredDocs = [
      'LICENSE',
      'PRIVACY.md',
      'THIRD_PARTY_NOTICES.md',
      'SECURITY.md',
      'CONTRIBUTING.md',
      'CODE_OF_CONDUCT.md',
      'CHANGELOG.md',
      'DISTRIBUTION.md',
      'README.md',
    ];

    test('required open-source / legal documents exist and are non-empty', () {
      for (final doc in requiredDocs) {
        final file = File(doc);
        expect(file.existsSync(), isTrue, reason: '$doc is missing');
        expect(file.readAsStringSync().trim().length, greaterThan(200),
            reason: '$doc is unexpectedly short');
      }
    });

    test('LICENSE is MIT and names the project owner', () {
      final license = _read('LICENSE');
      expect(license, contains('MIT License'));
      expect(license, contains('IT Club STK'));
      expect(license, contains('Permission is hereby granted, free of charge'));
      expect(license, contains('THE SOFTWARE IS PROVIDED "AS IS"'));
    });

    test('version 1.0.0 is consistent across pubspec, brand and CHANGELOG', () {
      final pubspec = _read('pubspec.yaml');
      expect(pubspec, contains('version: ${AppBrand.appVersion}+${AppBrand.buildNumber}'));
      expect(AppBrand.appVersion, '1.0.0');
      expect(AppBrand.buildNumber, greaterThan(0));

      final changelog = _read('CHANGELOG.md');
      final heading = RegExp(r'^## \[([0-9]+\.[0-9]+\.[0-9]+)\]', multiLine: true)
          .firstMatch(changelog);
      expect(heading, isNotNull);
      expect(heading!.group(1), AppBrand.appVersion);
      expect(changelog, contains('## [1.0.0]'));

      final readme = _read('README.md');
      expect(readme, contains('1.0.0'));
    });

    test('every direct pubspec dependency is attributed in THIRD_PARTY_NOTICES', () {
      final deps = _declaredDependencies(_read('pubspec.yaml'));
      expect(deps, containsAll(<String>[
        'material_ui',
        'cupertino_ui',
        'shared_preferences',
        'provider',
        'file_picker',
        'path_provider',
        'flutter_markdown_plus',
        'webview_flutter',
        'share_plus',
        'crypto',
      ]));
      final notices = _read('THIRD_PARTY_NOTICES.md');
      for (final dep in deps) {
        expect(notices, contains('`$dep`'),
            reason: '$dep is in pubspec.yaml but missing from THIRD_PARTY_NOTICES.md');
      }
    });

    test('THIRD_PARTY_NOTICES covers the licenses of direct deps', () {
      final notices = _read('THIRD_PARTY_NOTICES.md');
      expect(notices, contains('MIT License'));
      expect(notices, contains('BSD 3-Clause'));
      expect(notices, contains('Apache License 2.0'));
      expect(notices, contains('Mozilla Public License 2.0'));
      expect(notices, contains('Notepad++'));
      expect(notices, contains('IT Club STK'));
      expect(notices, contains('1.0.0+1'));
    });

    test('privacy policy promises offline/no-telemetry behaviour', () {
      final privacy = _read('PRIVACY.md');
      expect(privacy, contains('INTERNET'));
      expect(privacy.toLowerCase(), contains('does not collect'));
      expect(privacy.toLowerCase(), contains('no analytics'));
      expect(privacy, contains('Storage Access Framework'));
      expect(privacy, contains('1.0.0'));
    });

    test('Android build scripts never request the INTERNET permission', () {
      for (final path in [
        'scripts/prepare_android.sh',
        '.github/workflows/build-apk.yml',
      ]) {
        final script = _read(path);
        expect(script.toLowerCase(), isNot(contains('permission.internet')),
            reason: '$path must keep the app offline');
        expect(script, contains('android.permission.MANAGE_EXTERNAL_STORAGE'));
      }
    });

    test('README links every legal/community document', () {
      final readme = _read('README.md');
      for (final doc in [
        'LICENSE',
        'PRIVACY.md',
        'THIRD_PARTY_NOTICES.md',
        'SECURITY.md',
        'CONTRIBUTING.md',
        'CODE_OF_CONDUCT.md',
        'CHANGELOG.md',
        'DISTRIBUTION.md',
      ]) {
        expect(readme, contains('($doc)'), reason: 'README should link $doc');
      }
    });

    test('all four locales hold the documented 276 keys', () {
      expect(AppBrand.supportedLocales, ['az', 'tr', 'en', 'ru']);
      for (final lang in AppBrand.supportedLocales) {
        final decoded =
            json.decode(_read('assets/l10n/$lang.json')) as Map<String, dynamic>;
        expect(_flatten(decoded).length, 276, reason: '$lang.json key count');
      }
      expect(_read('README.md'), contains('276'));
      expect(_read('docs/LOCALIZATION_QA.md'), contains('276'));
    });

    test('README and DISTRIBUTION document the release checks', () {
      final readme = _read('README.md');
      expect(readme, contains('185 test'));
      expect(readme, contains('Versiya'));
      final distribution = _read('DISTRIBUTION.md');
      expect(distribution, contains('1.0.0+1'));
      expect(distribution, contains('THIRD_PARTY_NOTICES.md'));
      expect(distribution, contains('185 unit + widget + release tests'));
    });
  });
}
