import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/app_brand.dart';
import '../encoding/text_encodings.dart';
import '../models/toolbar_custom_symbol.dart';
import '../theme/app_themes.dart';

/// Persistent app-level controller for instant language, theme, editor & toolbar preferences.
class AppSettingsController extends ChangeNotifier {
  AppSettingsController({
    Locale initialLocale = const Locale('az'),
    AppThemeId initialTheme = AppThemeId.dark,
  })  : _locale = initialLocale,
        _themeId = initialTheme;

  static const String _prefLocaleKey = 'stkpad_locale';
  static const String _prefThemeKey = 'stkpad_theme';
  static const String _prefFontSizeKey = 'stkpad_font_size';
  static const String _prefTabSizeKey = 'stkpad_tab_size';
  static const String _prefUseSpacesKey = 'stkpad_use_spaces';
  static const String _prefWordWrapKey = 'stkpad_word_wrap';
  static const String _prefLineNumbersKey = 'stkpad_line_numbers';
  static const String _prefAutoIndentKey = 'stkpad_auto_indent';
  static const String _prefAutoCloseKey = 'stkpad_auto_close_pairs';
  static const String _prefPinchZoomKey = 'stkpad_pinch_zoom';
  static const String _prefHapticKey = 'stkpad_haptic';
  static const String _prefRestoreSessionKey = 'stkpad_restore_session';
  static const String _prefShowToolbarKey = 'stkpad_show_toolbar';
  static const String _prefToolbarSymbolsKey = 'stkpad_toolbar_symbols';
  static const String _prefCustomSymbolsKey = 'stkpad_custom_toolbar_symbols';
  static const String _prefLintEnabledKey = 'stkpad_lint_enabled';
  static const String _prefFormatOnSaveKey = 'stkpad_format_on_save';
  static const String _prefDefaultLineEndingKey = 'stkpad_default_line_ending';
  static const String _prefDefaultEncodingKey = 'stkpad_default_encoding';
  static const String _prefBackupOnSaveKey = 'stkpad_backup_on_save';

  static const List<int> allowedTabSizes = [2, 4, 8];
  static const List<String> allowedLineEndings = ['LF', 'CRLF'];

  static const List<String> defaultToolbarSymbols = [
    '{', '}', '[', ']', '(', ')', '<', '>', '=', ';', ':', "'", '"', '/', '\\', '|', '&',
  ];

  Locale _locale;
  AppThemeId _themeId;
  double _fontSize = 14.0;
  int _tabSize = 4;
  bool _useSpaces = true;
  bool _wordWrap = false;
  bool _showLineNumbers = true;
  bool _autoIndent = true;
  bool _autoClosePairs = true;
  bool _pinchZoom = true;
  bool _hapticFeedback = true;
  bool _restoreSession = true;
  bool _showKeyboardToolbar = true;
  bool _lintEnabled = true;
  bool _formatOnSave = false;
  String _defaultLineEnding = 'LF';
  AppEncoding _defaultEncoding = AppEncoding.utf8;
  bool _backupOnSave = false;
  List<String> _toolbarSymbols = List<String>.from(defaultToolbarSymbols);
  List<ToolbarCustomSymbol> _customSymbols = [];
  Timer? _fontPersistTimer;

  Locale get locale => _locale;
  AppThemeId get themeId => _themeId;
  ThemeData get themeData => AppThemes.build(_themeId);
  double get fontSize => _fontSize;
  int get tabSize => _tabSize;
  bool get useSpaces => _useSpaces;
  bool get wordWrap => _wordWrap;
  bool get showLineNumbers => _showLineNumbers;
  bool get autoIndent => _autoIndent;
  bool get autoClosePairs => _autoClosePairs;
  bool get pinchZoom => _pinchZoom;
  bool get hapticFeedback => _hapticFeedback;
  bool get restoreSession => _restoreSession;
  bool get showKeyboardToolbar => _showKeyboardToolbar;
  bool get lintEnabled => _lintEnabled;
  bool get formatOnSave => _formatOnSave;
  String get defaultLineEnding => _defaultLineEnding;
  AppEncoding get defaultEncoding => _defaultEncoding;
  bool get backupOnSave => _backupOnSave;
  List<String> get toolbarSymbols => List.unmodifiable(_toolbarSymbols);
  List<ToolbarCustomSymbol> get customSymbols =>
      List.unmodifiable(_customSymbols);

  /// Validates a new custom symbol and returns an error code
  /// (`required`, `tooLong`, `exists`) or null when it can be added.
  static String? validateCustomSymbol(
    String raw, {
    required Iterable<String> toolbarSymbols,
    required Iterable<ToolbarCustomSymbol> customSymbols,
  }) {
    final symbol = raw.trim();
    if (symbol.isEmpty) return 'required';
    if (symbol.runes.length > ToolbarCustomSymbol.maxSymbolLength) {
      return 'tooLong';
    }
    if (customSymbols.any((c) => c.symbol == symbol) ||
        toolbarSymbols.contains(symbol)) {
      return 'exists';
    }
    return null;
  }

  /// Adds [entry] to the developer toolbar. Returns false when invalid or a
  /// duplicate.
  Future<bool> addCustomToolbarSymbol(ToolbarCustomSymbol entry) async {
    final symbol = entry.symbol.trim();
    final error = validateCustomSymbol(
      symbol,
      toolbarSymbols: _toolbarSymbols,
      customSymbols: _customSymbols,
    );
    if (error != null) return false;
    _customSymbols = [
      ..._customSymbols,
      entry.copyWith(symbol: symbol, name: entry.name.trim()),
    ];
    notifyListeners();
    await _persistCustomSymbols();
    return true;
  }

  Future<void> removeCustomToolbarSymbol(String symbol) async {
    if (!_customSymbols.any((c) => c.symbol == symbol)) return;
    _customSymbols =
        _customSymbols.where((c) => c.symbol != symbol).toList(growable: false);
    notifyListeners();
    await _persistCustomSymbols();
  }

  Future<void> _persistCustomSymbols() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefCustomSymbolsKey,
        json.encode(_customSymbols.map((c) => c.toJson()).toList()),
      );
    } catch (_) {
      // Preference persistence is best-effort.
    }
  }

  /// Snaps arbitrary tab sizes to the values offered by the settings dropdown.
  static int snapTabSize(int value) {
    var best = allowedTabSizes.first;
    var bestDiff = (value - best).abs();
    for (final candidate in allowedTabSizes.skip(1)) {
      final diff = (value - candidate).abs();
      if (diff < bestDiff) {
        best = candidate;
        bestDiff = diff;
      }
    }
    return best;
  }

  Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLang = prefs.getString(_prefLocaleKey);
      final savedTheme = prefs.getString(_prefThemeKey);

      if (savedLang != null && AppBrand.supportedLocales.contains(savedLang)) {
        _locale = Locale(savedLang);
      }
      if (savedTheme != null) {
        _themeId = AppThemeIdX.fromKey(savedTheme);
      }
      final rawFont = prefs.get(_prefFontSizeKey);
      if (rawFont is num) {
        _fontSize = rawFont.toDouble().clamp(10.0, 28.0).toDouble();
      } else {
        _fontSize = 14.0;
      }
      final rawTab = prefs.get(_prefTabSizeKey);
      _tabSize = rawTab is int ? snapTabSize(rawTab) : 4;
      _useSpaces = prefs.getBool(_prefUseSpacesKey) ?? true;
      _wordWrap = prefs.getBool(_prefWordWrapKey) ?? false;
      _showLineNumbers = prefs.getBool(_prefLineNumbersKey) ?? true;
      _autoIndent = prefs.getBool(_prefAutoIndentKey) ?? true;
      _autoClosePairs = prefs.getBool(_prefAutoCloseKey) ?? true;
      _pinchZoom = prefs.getBool(_prefPinchZoomKey) ?? true;
      _hapticFeedback = prefs.getBool(_prefHapticKey) ?? true;
      _restoreSession = prefs.getBool(_prefRestoreSessionKey) ?? true;
      _showKeyboardToolbar = prefs.getBool(_prefShowToolbarKey) ?? true;
      _lintEnabled = prefs.getBool(_prefLintEnabledKey) ?? true;
      _formatOnSave = prefs.getBool(_prefFormatOnSaveKey) ?? false;
      final savedEnding = prefs.getString(_prefDefaultLineEndingKey);
      _defaultLineEnding = allowedLineEndings.contains(savedEnding)
          ? savedEnding!
          : 'LF';
      final savedEncoding = prefs.getString(_prefDefaultEncodingKey);
      _defaultEncoding = AppEncoding.values.firstWhere(
        (e) => e.key == savedEncoding,
        orElse: () => AppEncoding.utf8,
      );
      _backupOnSave = prefs.getBool(_prefBackupOnSaveKey) ?? false;
      final savedSyms = prefs.getStringList(_prefToolbarSymbolsKey);
      if (savedSyms != null && savedSyms.isNotEmpty) {
        _toolbarSymbols = List<String>.from(savedSyms);
      }
      final rawCustom = prefs.getString(_prefCustomSymbolsKey);
      if (rawCustom != null && rawCustom.isNotEmpty) {
        try {
          final decoded = json.decode(rawCustom);
          if (decoded is List) {
            final parsed = <ToolbarCustomSymbol>[];
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                final entry = ToolbarCustomSymbol.fromJson(item);
                if (entry.symbol.isNotEmpty &&
                    entry.symbol.runes.length <=
                        ToolbarCustomSymbol.maxSymbolLength &&
                    !parsed.any((e) => e.symbol == entry.symbol)) {
                  parsed.add(entry);
                }
              }
            }
            _customSymbols = parsed;
          }
        } catch (_) {
          _customSymbols = [];
        }
      }
      notifyListeners();
    } catch (_) {
      // Corrupted or unavailable preferences: keep safe defaults.
    }
  }

  Future<void> setLocale(String languageCode) async {
    if (!AppBrand.supportedLocales.contains(languageCode)) return;
    if (_locale.languageCode == languageCode) return;
    _locale = Locale(languageCode);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefLocaleKey, languageCode);
  }

  Future<void> setTheme(AppThemeId id) async {
    if (_themeId == id) return;
    _themeId = id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefThemeKey, id.key);
  }

  Future<void> setFontSize(double value) async {
    final next = value.clamp(10.0, 28.0).toDouble();
    if ((next - _fontSize).abs() < 0.05) return;
    _fontSize = next;
    notifyListeners();
    // Debounced so pinch/slider drags do not hammer SharedPreferences.
    _fontPersistTimer?.cancel();
    _fontPersistTimer = Timer(const Duration(milliseconds: 250), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble(_prefFontSizeKey, _fontSize);
      } catch (_) {
        // Preference persistence is best-effort.
      }
    });
  }

  Future<void> setTabSize(int size) async {
    final next = snapTabSize(size);
    if (_tabSize == next) return;
    _tabSize = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefTabSizeKey, _tabSize);
  }

  Future<void> setUseSpaces(bool value) async {
    if (_useSpaces == value) return;
    _useSpaces = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefUseSpacesKey, value);
  }

  Future<void> toggleWordWrap() async {
    _wordWrap = !_wordWrap;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefWordWrapKey, _wordWrap);
  }

  Future<void> setShowLineNumbers(bool value) async {
    if (_showLineNumbers == value) return;
    _showLineNumbers = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefLineNumbersKey, value);
  }

  Future<void> setAutoIndent(bool value) async {
    if (_autoIndent == value) return;
    _autoIndent = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAutoIndentKey, value);
  }

  Future<void> setAutoClosePairs(bool value) async {
    if (_autoClosePairs == value) return;
    _autoClosePairs = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAutoCloseKey, value);
  }

  Future<void> setPinchZoom(bool value) async {
    if (_pinchZoom == value) return;
    _pinchZoom = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefPinchZoomKey, value);
  }

  Future<void> setHapticFeedback(bool value) async {
    if (_hapticFeedback == value) return;
    _hapticFeedback = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefHapticKey, value);
  }

  Future<void> setRestoreSession(bool value) async {
    if (_restoreSession == value) return;
    _restoreSession = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefRestoreSessionKey, value);
  }

  Future<void> setShowKeyboardToolbar(bool value) async {
    if (_showKeyboardToolbar == value) return;
    _showKeyboardToolbar = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefShowToolbarKey, value);
  }

  Future<void> setLintEnabled(bool value) async {
    if (_lintEnabled == value) return;
    _lintEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefLintEnabledKey, value);
  }

  Future<void> setFormatOnSave(bool value) async {
    if (_formatOnSave == value) return;
    _formatOnSave = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefFormatOnSaveKey, value);
  }

  Future<void> setDefaultLineEnding(String value) async {
    if (!allowedLineEndings.contains(value) ||
        _defaultLineEnding == value) {
      return;
    }
    _defaultLineEnding = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefDefaultLineEndingKey, value);
  }

  Future<void> setDefaultEncoding(AppEncoding value) async {
    if (_defaultEncoding == value) return;
    _defaultEncoding = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefDefaultEncodingKey, value.key);
  }

  Future<void> setBackupOnSave(bool value) async {
    if (_backupOnSave == value) return;
    _backupOnSave = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefBackupOnSaveKey, value);
  }

  Future<void> setToolbarSymbols(List<String> symbols) async {
    if (symbols.isEmpty) return;
    _toolbarSymbols = List<String>.from(symbols);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefToolbarSymbolsKey, _toolbarSymbols);
  }

  Future<void> resetToolbarSymbols() async {
    _toolbarSymbols = List<String>.from(defaultToolbarSymbols);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefToolbarSymbolsKey, _toolbarSymbols);
  }

  @override
  void dispose() {
    _fontPersistTimer?.cancel();
    super.dispose();
  }
}
