# Localization & Developer Terminology QA Report

This audit covers all **415 localization keys** across `assets/l10n/en.json`, `assets/l10n/az.json`, `assets/l10n/tr.json`, and `assets/l10n/ru.json`.

## Automated Checks
- Automated by `test/l10n/l10n_parity_test.dart` (run via `flutter test --no-pub`).
- **Key parity**: 415 / 415 keys present in every language (0 missing, 0 extra).
- **Empty strings**: 0 empty values.
- **Placeholder parity**: `{count}`-style placeholders match the English string for every key.
- **Usage coverage**: every literal `tr('...')` key in `lib/` exists in `en.json`, and every `CodeLanguage` / `AppEncoding` enum has its `languages.*` / `encodings.*` key.

## Developer Terminology QA Corrections

| Concept (EN) | Rejected / Literal Draft | Corrected Standard Term | Rationale |
|---|---|---|---|
| **Syntax highlighting** (`az`) | *Sintaksis işıqlandırması* | **Sintaksis vurğulaması** | Standard Azerbaijani CS/editor term; avoids literal "lighting up". |
| **Syntax highlighting** (`tr`) | *Sentaks aydınlatma* | **Sözdizimi vurgulama** | Matches official Turkish VS Code / Notepad++ localization. |
| **Syntax highlighting** (`ru`) | *Освещение синтаксиса* | **Подсветка синтаксиса** | Standard Russian IDE terminology. |
| **Encoding** (`az`) | *Şifrələmə* | **Kodlaşdırma** | *Şifrələmə* means encryption; file character sets use *kodlaşdırma*. |
| **Encoding** (`tr`) | *Şifreleme* | **Karakter kodlaması** | Clear distinction from cryptography in file menus. |
| **Encoding** (`ru`) | *Шифрование* | **Кодировка** | Standard Russian term for character encodings (UTF-8, Windows-1251, etc.). |
| **Regular expression / Regex** (`az`) | *Adi ifadə* | **Müntəzəm ifadə (Regex)** | Accurate formal CS translation with `(Regex)` preserved for discoverability. |
| **Regular expression / Regex** (`tr`) | *Normal ifade* | **Düzenli ifade (Regex)** | Official Turkish CS terminology. |
| **Regular expression / Regex** (`ru`) | *Обычное выражение* | **Регулярное выражение (Regex)** | Standard Russian CS terminology. |
| **Word wrap** (`az`) | *Söz bükülməsi* | **Sətir daşınması** | Natural Azerbaijani UI phrasing for wrapping long lines inside the viewport. |
| **Word wrap** (`tr`) | *Kelime sarma* | **Sözcük kaydırma** | Exact official Notepad++ / VS Code Turkish label. |
| **Word wrap** (`ru`) | *Обёртка слов* | **Перенос строк** | Standard Russian editor term (used in Notepad++, VS Code, JetBrains). |
| **Indentation / Auto-indent** (`az`) | *Boşluq çəkisi / Avto-boşluq* | **Girinti / Avtomatik girinti** | Accurate typographical and editor term. |
| **Indentation / Auto-indent** (`tr`) | *İçeri çekme* | **Girinti / Otomatik girintileme** | Standard Turkish IDE phrasing. |
| **Indentation / Auto-indent** (`ru`) | *Втягивание* | **Отступ / Автоотступ** | Standard Russian editor phrasing. |
| **Read-only** (`az`) | *Tək oxuma* | **Yalnız oxumaq üçün** | Standard OS/Android Azerbaijani localization. |
| **Read-only** (`tr`) | *Sadece oku* | **Salt okunur** | Official Turkish OS and editor label. |
| **Read-only** (`ru`) | *Читать только* | **Только чтение** | Standard Russian file attribute label. |
| **Code folding** (`az`) | *Kod bükülməsi* | **Kod qatlaması** | Clear, idiomatic phrasing for collapsing/expanding blocks. |
| **Code folding** (`ru`) | *Складывание кода* | **Сворачивание кода** | Standard JetBrains / VS Code Russian term. |
| **Bracket matching** (`ru`) | *Совпадение скобок* | **Подсветка парных скобок** | Matches user expectation in desktop Notepad++. |
| **Case-sensitive** (`ru`) | *Чувствительность к случаю* | **Учитывать регистр** | Avoids false friend *случай*; exact standard IDE label. |
| **Whole word** (`tr`) | *Bütün kelime* | **Tam sözcük** | Exact Notepad++ Turkish label. |
| **Whole word** (`ru`) | *Целое слово* | **Слово целиком** | Exact VS Code / Notepad++ Russian label. |

## Responsive & Locale Matrix Coverage
- `test/widget/responsive_locale_matrix_test.dart` renders the editor and the settings screen across all four locales (`az`, `tr`, `en`, `ru`), three viewports (`360x800`, `800x1280`, `1280x800`) and text scales `1.0`, `1.5`, `2.0` (40 widget tests).
- Every combination must lay out without RenderFlex overflow or Flutter exceptions; the editor app menu must open cleanly and the settings list must scroll to its last tile.
- A narrow desktop window revealed an overflowing editor app-bar title; the title row is now flexible and ellipsizes instead of overflowing.
- `test/l10n/l10n_parity_test.dart` also verifies that the JSON files are valid UTF-8 without a BOM and that `AppBrand.supportedLocales` matches the files in `assets/l10n/`.