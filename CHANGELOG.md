# Changelog — STKPad++ Mobile

Bütün əhəmiyyətli dəyişikliklər bu faylda qeyd olunur. Format
[Keep a Changelog](https://keepachangelog.com/) prinsipinə əsaslanır, versiya
nömrəsi [Semantic Versioning](https://semver.org/) izləyir.

## [1.1.0] — 2026-12-25

Android üçün 1.1 buraxılışı — edge-to-edge düzen, brend yenilənməsi, custom
toolbar simvolları və klaviatura təcrübəsi.

### Added

- **Custom toolbar simvolları**: istifadəçi öz simvolunu/Adını/kateqoriyasını
  əlavə edə bilər (`ToolbarCustomSymbol`), `stkpad_custom_toolbar_symbols`
  prefs-də saxlanılır, `DevToolbar`-da custom çip kimi görünür, uzun basma ilə
  silinir, Settings customizer-də idarə olunur. 4 dildə yeni `toolbar.*`
  açarları.
- **Sistem klaviaturası qısayolları**: `CallbackShortcuts` ilə Ctrl+S,
  Ctrl+Shift+S, Ctrl+N, Ctrl+O, Ctrl+W, Ctrl+Tab, Ctrl+F/H, Ctrl+P, Ctrl+Z/Y,
  Ctrl+=/−/0, Ctrl+G, Ctrl+/ və F1 kömək dialoqu (`shortcuts.*` açarları).
- **Sağ klik / uzun basma menyusu**: tablar üçün tab menyusu, fayl/qovluq və
  son fayllar üçün kontekst menyusu (aç, adını dəyiş, sil, son fayllardan çıxar).
- **Command palette**: yuxarı/aşağı oxlarla seçim, Enter ilə ilk nəticəni işə
  salma.
- **Enter ilə təsdiq**: ad dəyişmə, yeni qovluq/fayl, sətirə keç, axtar/dəyiş
  və custom simvol dialoqlarında klaviatura Enter/Rədd et təsdiqi.
- 4 dildə cəmi **322 açar** (`az/tr/en/ru`, tam parity) və 3 yeni platform
  testi (`test/platform/v11_android_features_test.dart`).

### Changed

- **Edge-to-edge (Android)**: `WindowCompat.setDecorFitsSystemWindows(window,
  false)`, şəffaf status/naviqasiya barları və `SystemUiMode.edgeToEdge`; bütün
  ekranlar məzmunu `SafeArea` ilə sistem inset-lərindən kənarda saxlayır.
- **Ölçü/overflow düzəlişləri**: Settings toolbar customizer scroll edilə bilən
  panelə çevrildi, Settings/files/preview/diff/permissions ekranları `SafeArea`
  ilə əhatə olundu.
- **UI polish**: AppBar-da loqo plitəsi, geniş ekranlarda aktiv tab adı, tam
  pill-şəkilli status bar (`_StatusPill`: Ln/Col, read-only, highlight,
  diaqnostika, LF/encoding/dil) və `_KeyHint` widget-i.
- **Brend**: tətbiq adı/launcher label-ı, lokalizasiyadaki `app.name`, kod
  şablonları və qarşılama mətni **STKPad++** olaraq yeniləndi.
- Versiya `1.0.0+1` → **`1.1.0+2`** (`pubspec.yaml`, `AppBrand.appVersion`,
  `AppBrand.buildNumber`); `README.md`, `DISTRIBUTION.md`,
  `THIRD_PARTY_NOTICES.md`, `PRIVACY.md`, `docs/LOCALIZATION_QA.md`,
  `docs/ANALYSIS.md` yeniləndi (189 test, 322 açar).

## [1.0.0] — 2026-12-25

İlk stabil açıq mənbə buraxılışı — GitHub Releases vasitəsilə APK olaraq
yayımlanır.

- Versiya `1.0.0+1` (`pubspec.yaml`, `AppBrand.appVersion`,
  `AppBrand.buildNumber`).
- Animasiyalı splash və keçidlər, offline redaktor, 17 dil, 4 dilli interfeys,
  SAF ilə yerində redaktə, Open-With/Share, UTF-32, folding və böyük fayl
  vurğulaması 0.7.1-dəki bütün düzəlişlərlə birlikdə.
- Hüquqi paket tamdır: MIT `LICENSE`, `THIRD_PARTY_NOTICES.md`, `PRIVACY.md`,
  `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`; tətbiqdə açıq mənbə
  lisenziyaları ekranı.
- GitHub Actions: `v*` teqi push olunanda APK build edilir, SHA-256 yoxlama
  faylı ilə birlikdə GitHub Release-ə əlavə olunur.

## [0.7.1] — 2026-12-25

İlk açıq mənbə, yayıma hazır buraxılış.

### Added

- **Animasiyalı açılış (splash) ekranı**: loqo, ad, şüar və versiyanın
  ölçü/fade/slide animasiyası, deterministik irəliləyiş göstəricisi; splash
  bitdikdə redaktora `AnimatedSwitcher` (fade + scale) keçidi. Geri düyməsi
  splash-ə qayıtmır.
- **Keçid animasiyaları**: bütün platformalarda vahid
  `AppPageTransitionsBuilder` (fade + slide + scale), tema dəyişikliyi üçün
  `themeAnimationDuration` / `themeAnimationCurve`, tab keçidi və
  folding/edit rejimi üçün `AnimatedSwitcher`/`AnimatedContainer`.
- **Hərəkəti azaltma dəstəyi**: `MediaQuery.disableAnimations` aktiv olduqda
  splash birbaşa redaktora keçir, route keçidləri animasiyasız olur.
- `AppMotion` hərəkət token-ları və `AppProgressBar` ortaq komponenti
  (`lib/core/theme/app_page_transitions.dart`).
- **Hüquqi və icma sənədləri**: `PRIVACY.md`, `THIRD_PARTY_NOTICES.md`,
  `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, bu `CHANGELOG.md`.
- About ekranında **Açıq mənbə lisenziyaları** (`showLicensePage`) sətri və
  MIT lisenziya qeydi; 4 dildə `about.viewLicenses` açarı (cəmi **276 açar**).
- Release testləri: animasiya/splash/reduced-motion widget testləri, versiya
  uyğunluğu (pubspec ↔ `AppBrand`) və leqal sənədlərin yoxlanması.

### Changed

- Versiya `0.4.0+4` → **`0.7.1+7`** (`pubspec.yaml` və `AppBrand.appVersion` /
  `AppBrand.buildNumber`).
- Bütün rənglər tema/token-lərdən (`ColorScheme`, `AppThemeTokens`).
- Sənədləşmə yeniləndi: `README.md`, `DISTRIBUTION.md`, `docs/ANALYSIS.md`,
  `docs/LOCALIZATION_QA.md` (185 test, 276 açar).

### Fixed (əvvəlki 0.4.0-dan bəri)

- **Android Open-With / Share**: `ACTION_VIEW`, `ACTION_SEND` və
  `ACTION_SEND_MULTIPLE` intent-ləri native `MainActivity` tərəfindən qəbul
  edilir, `stkpad/platform` kanalı ilə Dart-a ötürülür və fayl/mətn tab kimi
  açılır (soyuq start, resume, işlək app).
- **SAF ilə yerində redaktə**: fayl app data qovluğuna kopyalanmır; `Save`
  orijinal `content://` URI-yə yazır, persistable icazə saxlanılır.
- **İcazə axını**: ilk açılış dialoqu və Settings-də yaddaşa giriş icazəsi
  ekranı; Android 6–10 runtime icazə, Android 11+ "All files access";
  imtina halında SAF işləməyə davam edir.
- **Redaktə edilə bilən folding**: sətrə/başlığa toxunanda avtomatik açılır,
  kursor sətrə qoyulur; klaviatura paneli folding-də də görünür.
- **UTF-32 LE/BE** encoding aşkarlanması, BOM-suz heuristika və encode/decode;
  4 dildə `encodings.utf32le` / `encodings.utf32be`.
- **Diaqnostika**: JS/TS regex literal-ları mötərizə balansından çıxarılır;
  Python girinti səhvləri (gözlənilən blok, artıq girinti, uyğunsuz dedent)
  aşkarlanır.
- **Böyük fayllar**: 120 000+ simvollu sənədlərdə vurğulama caret ətrafındakı
  pəncərədə davam edir, yerdə qalanı düz mətn kimi göstərilir.
- Syntax highlighting, tokenizer, formatter, diff, search/replace, preview,
  developer tools və undo/redo üzrə əvvəlki buraxılışda aşkarlanmış xətalar
  (ətraflı: `docs/ANALYSIS.md`).

## [0.4.0]

- İlkin daxili buraxılış: çoxtablı redaktor, 17 dil üçün sintaksis
  vurğulaması, temalar, 4 dilli lokalizasiya, formatlaşdırma alətləri,
  preview, diff, developer tools, SAF və intent dəstəyi.
