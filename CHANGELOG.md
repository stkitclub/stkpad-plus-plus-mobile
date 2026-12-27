# Changelog — STKPad++ Mobile

Bütün əhəmiyyətli dəyişikliklər bu faylda qeyd olunur. Format
[Keep a Changelog](https://keepachangelog.com/) prinsipinə əsaslanır, versiya
nömrəsi [Semantic Versioning](https://semver.org/) izləyir.

## [1.3.0] — 2026-12-27

Android buraxılışı 1.3.0: sətir əməliyyatları, axtarış və parametrlər, bərpa/konflikt qoruması, geniş ekran düzümü, planşet düzümü və əlçatanlıq.

- Versiya `1.3.0+4` (`pubspec.yaml`, `AppBrand.appVersion`, `AppBrand.buildNumber`); `CHANGELOG.md` `[1.3.0]` və sənədlər sinxron.
- **Sətir əməliyyatları, bookmark və outline (A2)**: `EditorTab` / paylaşılan `EditingOps` səviyyəsində sətir duplikasiyası, silmə, yuxarı/aşağı köçürmə, sıralama, təkrar sətirlərin silinməsi, trim və böyük/kiçik hərf çevirmə; bookmark API-si, növbəti/əvvəlki bookmark və klaviatura qısayolları; lokallaşdırılmış Outline paneli və status sətrində bookmark pill-i; `stkpad_core` üçün property əsaslı testlər.
- **Axtarış və dəyişdirmə (A3)**: seçim daxilində axtarış (`inSelection`), yanlış regex üçün canlı xəta önizləməsi (`regexError`), qovluq üzrə axtarış (`FolderSearch`), nəticə sayları, sıfır uyğunluq və seçim mesajları; bütün yeni mətnlər 4 dildə.
- **Formatlaşdırma və parametrlər (A4)**: saxlayarkən formatlaşdırma (`formatOnSave`) və yeni fayllar üçün standart sətir sonluğu / kodlaşdırma seçimləri (`defaultLineEnding`, `defaultEncoding`); Settings-də idarəetmə və `WorkspaceController` I/O axınında tətbiq.
- **Bərpa və fayl qoruması (B)**: yarımçıq sessiyadan yadda saxlanmamış qaralamaların bərpası (`stkpad_recovery_drafts`, `restoreRecoveryDrafts`, `discardRecoveryDrafts`) və açılışda bərpa/imtina dialoqu; xarici fayl dəyişikliklərinin aşkarlanması (`checkExternalConflict`, `reloadTabFromDisk`) və **Overwrite / Reload from disk / Cancel** dialoqu; atomik `.tmp` + rename yazma və istəyə bağlı `.bak` ehtiyat nüsxəsi (`backupOnSave`).
- **UI düzüm matrisi (D+E)**: 4 dil × 3 ekran ölçüsü (`360x800`, `800x1280`, `1280x800`) × 3 mətn miqyası (`1.0`, `1.5`, `2.0`) üçün redaktor, açılan menyu və dar ekranda Settings səhifəsi üçün overflow testləri; dar AppBar başlığında daşmanın düzəldilməsi; l10n parity testlərinə UTF-8/BOM-suz JSON və dörd dil faylının mövcudluğu yoxlamaları; `docs/LOCALIZATION_QA.md`-də matris örtüyü.
- **Planşet düzümü, əlçatanlıq və SAF qovluq ağacı (G)**: 840 px-dən enli ekranlarda redaktorun yanında daimi iş sahəsi paneli (`FileBrowserScreen(embedded: true)`, iki panelli planşet düzümü); `PopScope` ilə Android 13+ proqnozlaşdırılan geri jesti (təmiz sənəddə sistem jesti işləyir, yadda saxlanmamış dəyişiklik varsa **Save all / Discard / Cancel** dialoqu); TalkBack semantik etiketləri (tablar, bağlama düymələri, redaktor sahəsi, status pill-ləri, SAF ağacı); `ACTION_OPEN_DOCUMENT_TREE` əsaslı `SafTreeScreen` (qovluqların tənbəl açılması, `listTreeChildren`, faylların orijinal SAF URI-ləri ilə açılması, yeniləmə) və manifestdə `android:enableOnBackInvokedCallback="true"`.
- **Lokalizasiya**: 4 dildə (`az`, `tr`, `en`, `ru`) 420 açar, tam parity və placeholder uyğunluğu.
- **Testlər**: 296 test — yeni editing ops property testləri, axtarış/qovluq axtarışı, parametrlər, bərpa/konflikt, responsive-locale matrisi, SAF ağacı, planşet/geri düyməsi/semantika widget testləri və release sənəd yoxlamaları.

## [1.2.0] — 2026-12-26

Android buraxılışı 1.2.0: canlı sintaksis diaqnostikası, Problems paneli, paylaşılan `stkpad_core` və lint/dil düzəlişləri.

- Versiya `1.2.0+3` (`pubspec.yaml`, `AppBrand.appVersion`, `AppBrand.buildNumber`); `CHANGELOG.md` `[1.2.0]` və sənədlər sinxron.
- **Paylaşılan `stkpad_core` paketi**: tokenizer/language spec, formatter-lər, encoding, diff, tools və diaqnostika engine-i PC ilə ortaq saf Dart paketi kimi `packages/stkpad_core`-a çıxarıldı; tətbiq faylları nazik wrapper-lərə çevrildi. `xml 7.2.0` və `yaml 3.1.4` diaqnostika skanerləri üçün istifadə olunur (offline, yeni icazə tələb etmir).
- **Canlı diaqnostika**: JSON, YAML, XML, HTML, JS/TS, Python, C/C++/C#/Java/PHP, CSS və SQL skanerləri; xətalar və xəbərdarlıqlar `severity`, `ruleId`, sətir/sütun, lokallaşdırılmış mesaj və quick fix ilə. 120 000 simvoldan uzun fayllar fon isolate-də yoxlanılır; yazarkən köhnə markerlər dərhal silinir, 250 ms debounce və köhnə nəticələrin ləğvi var.
- **Problems paneli və status sətri**: mobil status sətrində `3 error · 1 warning` sayları və `Checking…`; panelə toxunmaq və ya menyudan **Problems** seçmək siyahını açır, elementə toxunmaq kursoru ora aparır, **Fix** düzəlişi tətbiq edir (undo ilə geri qaytarılır). `F8` / `Shift+F8` problemlər arasında keçir, command palette-də **Problems** əmri var.
- **Lint parametri**: **Settings → Live syntax checking** (`stkpad_lint_enabled`, default aktiv).
- **Sintaksis rəngləmə düzəlişləri**: JSON yalnız ikiqat dırnaqlı stringlər, CSS `#footer` selektor/operator ayrımı, C-family preprocessor, C# verbatim/interpolated/raw stringlər, C++ raw stringlər, Java/C# text block-lar, PHP `<?php` adaları, Python üçqat stringlər və s.
- **Lokalizasiya**: 4 dildə (`az`, `tr`, `en`, `ru`) 383 açar, tam parity və placeholder uyğunluğu; diaqnostika/panel/parametrlər/qısayollar tərcümə olunub.
- **Testlər**: 204 test — 67 `stkpad_core` diaqnostika testi (fuzz, 10 MB fayl, 100k mötərizə, BOM/CRLF), yeni tokenizer rəngləmə testləri, diaqnostika UI/panel/quick-fix/F8 testləri və lint parametri testi.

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
