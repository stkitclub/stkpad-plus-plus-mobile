import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../constants/app_brand.dart';

/// Structured JSON localization loader with English fallback and instant switching.
class AppLocalizations {
  AppLocalizations(this.locale, this._strings, this._fallback);

  final Locale locale;
  final Map<String, String> _strings;
  final Map<String, String> _fallback;

  static AppLocalizations of(BuildContext context) {
    final instance = Localizations.of<AppLocalizations>(context, AppLocalizations);
    assert(instance != null, 'AppLocalizations not found in widget tree');
    return instance!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static List<Locale> get supportedLocales =>
      AppBrand.supportedLocales.map(Locale.new).toList();

  /// Lookup a dot-separated key (e.g. 'editor.syntaxHighlighting').
  /// Supports simple `{param}` replacement.
  String tr(String key, {Map<String, Object>? params}) {
    var value = _strings[key] ?? _fallback[key] ?? key;
    if (params != null) {
      params.forEach((k, v) {
        value = value.replaceAll('{$k}', v.toString());
      });
    }
    return value;
  }

  static Future<Map<String, String>> _loadFlatMap(String langCode) async {
    final raw = await rootBundle.loadString('assets/l10n/$langCode.json');
    final decoded = json.decode(raw) as Map<String, dynamic>;
    final result = <String, String>{};
    _flatten(decoded, '', result);
    return result;
  }

  static void _flatten(
    Map<String, dynamic> source,
    String prefix,
    Map<String, String> target,
  ) {
    source.forEach((key, value) {
      final path = prefix.isEmpty ? key : '$prefix.$key';
      if (value is Map<String, dynamic>) {
        _flatten(value, path, target);
      } else {
        target[path] = value.toString();
      }
    });
  }
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppBrand.supportedLocales.contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async {
    final fallback = await AppLocalizations._loadFlatMap('en');
    final strings = locale.languageCode == 'en'
        ? fallback
        : await AppLocalizations._loadFlatMap(locale.languageCode);
    return AppLocalizations(locale, strings, fallback);
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) =>
      false;
}
