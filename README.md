# STKPad++ Mobile

**IT Club — ADNSU nəzdində Sənaye və Texnologiya Kolleci (STK, TGT STK)**
> *"Texnologiya hər kəs üçün!"*
>
> Chairman / Lead: **Cahandar Məcidli**

STKPad++ Mobile — Notepad++-dən ilhamlanan, offline işləyən, çoxdilli (AZ / TR / EN / RU) mobil kod redaktoru və yüngül IDE-dir. Flutter ilə yazılıb və Android üçün nəzərdə tutulub.

Layihə artıq `stkpad-src.zip` daxilində deyil: bütün mənbə kodu birbaşa bu repozitoriyanın kökündədir (open-source layout).

## Xüsusiyyətlər

- **Çoxtablı redaktor**: tab yaratma, dəyişmə, pinləmə, sıralama, dublikat, ad dəyişmə, bağlama.
- **16+ dil üçün sintaksis vurğulaması**: Python, JavaScript/TypeScript, HTML, CSS, C/C++, Java, C#, PHP, SQL, JSON, XML, Markdown, YAML, Bash.
- **Ağıllı redaktə**: avto-indent, bracket/quote auto-close, kod qatlaması (folding), sətir nömrələri, word-wrap, pinch-to-zoom.
- **Axtarış və dəyişdirmə**: Regex, böyük/kiçik hərfə həssaslıq, tam söz, bütün açıq tablarda axtarış, canlı highlight.
- **Fayl idarəsi**: lokal workspace (`Download/STKPadWorkspace` və ya app documents fallback), SAF import/export, son fayllar, fayl statistikası.
- **Formatlaşdırma və yoxlama**: JSON pretty/minify/validate, HTML/XML format, SQL keyword format, bracket diagnostics.
- **Preview**: Markdown və HTML üçün offline preview, split-view, HTML üçün JS console.
- **Developer tools**: Base64, URL encode/decode, SHA-256/SHA-1/MD5, hex color picker.
- **Diff**: iki açıq tab arasında LCS əsaslı sətir-sətir diff.
- **Temalar**: Dark, Light, AMOLED, Monokai, Dracula. Dizayn dili sakit, yüksək kontrastlı “drafting paper / carbon ink” istiqamətindədir: neytral qrafit səthlər, tək vurğu rəngi (cobalt + copper), 6–12 px künclər, nazik 1 px sərhədlər və monospace redaktor tokenləri. Bütün komponent rəngləri `ColorScheme` və `AppThemeTokens` (`ThemeExtension`) vasitəsilə gəlir; ekranlarda hardcoded hex rəng yoxdur.
- **Lokalizasiya**: Azərbaycan, Türk, English, Русский (252 açar, tam parity).
- **Session restore**: açıq tablar və redaktə parametrləri `SharedPreferences`-də saxlanılır.

## Texnologiyalar

- Flutter (stable) + Material 3 (`material_ui` + `cupertino_ui` compatibility packages)
- `provider`, `shared_preferences`, `file_picker`, `path_provider`
- `flutter_markdown_plus` (maintained fork; əvəz edilmiş `flutter_markdown` əvəzinə), `webview_flutter`, `share_plus`, `crypto`
- GitHub Actions ilə APK build + `flutter analyze` / `flutter test` gate

## Tələblər

- **Flutter stable** (lokal mühitdə test olunub: Flutter 3.50.4; kod `Color.withValues`, `Color.r/g/b`, `CardThemeData` kimi yeni API-lərdən istifadə edir, buna görə köhnə Flutter versiyaları ilə uyğun deyil).
- **Dart SDK 3.6+** (pubspec-dəki `>=3.3.0` məhdudiyyəti köhnədir; bax: [`docs/ANALYSIS.md`](docs/ANALYSIS.md)).
- Android build üçün **JDK 21** və **Android SDK**.
- CI build üçün heç bir lokal mühit lazım deyil.

## Test və analiz

```bash
flutter pub get
flutter analyze --no-pub   # No issues found!
flutter test --no-pub      # 127 test: unit + widget smoke
```

Testlər `test/` qovluğundadır: `DevUtils`, `PathUtils`, `SearchReplacer`, `TextEncodingCodec`, formatter-lər (`JsonTools`, `MarkupFormatter`, `SqlFormatter`, `BracketDiagnostics`), `EditorTab`, `line_diff`, `WorkspaceController`, `AppSettingsController`, lokalizasiya parity-si və tam tətbiq smoke widget testi. CI workflow-u (`build-apk.yml`) APK build-dən əvvəl `flutter analyze` və `flutter test` işlədir.

## Quraşdırma və işə salma

### 1. Repozitoriyanı klonla

```bash
git clone https://github.com/<owner>/stkpad-plus-plus-mobile.git
cd stkpad-plus-plus-mobile
```

### 2. Android layihəsini hazırla (lokal)

Repozitoriyada yalnız mənbə və `android_overlay/` var; `android/` qovluğu Flutter tərəfindən generasiya olunur (`.gitignore`-dadır). Hazırlıq skripti:

```bash
bash scripts/prepare_android.sh
```

Bu skript:
- `android/` yoxdursa `flutter create --platforms=android --org az.edu.adnsu.stk.itclub --project-name stkpad_mobile .` işlədir;
- `android_overlay/app/src/main/res/*` altındakı adaptiv ikonları və rəngləri tətbiq edir;
- `AndroidManifest.xml`-ə tətbiq adını (`STKPad++ Mobile`), round icon və Open-With/Share intent filtrlərini əlavə edir;
- `flutter pub get` işlədir.

### 3. APK build et

```bash
bash scripts/build_apk.sh
```

Nəticə: `build/app/outputs/flutter-apk/app-release.apk`.

> Qeyd: default release build debug açarı ilə imzalanır. Produksiya üçün imzalama qaydaları üçün [`DISTRIBUTION.md`](DISTRIBUTION.md)-ə baxın.

### 4. GitHub Actions ilə APK (telefondan belə)

`main`/`master` branch-inə push və ya **Actions → Build STKPad++ Mobile APK → Run workflow** etdikdə CI:
1. mənbəni təmiz `build_src/` qovluğuna köçürür;
2. Android layihəsini generasiya edir və overlay/manifest dəyişikliklərini tətbiq edir;
3. `flutter pub get` və `flutter build apk --release` işlədir;
4. **`STKPad++-Mobile-Release-APK`** adlı artifact yaradır (30 gün saxlanılır).

Artifact-ı **Actions → son run → Artifacts** bölməsindən yükləmək olar. Ətraflı: [`DISTRIBUTION.md`](DISTRIBUTION.md).

## Layihə strukturu

```text
.
├─ lib/
│  ├─ main.dart
│  ├─ core/
│  │  ├─ constants/      # brend, rənglər, versiya
│  │  ├─ diff/           # LCS sətir diff
│  │  ├─ encoding/       # UTF-8/16, ISO-8859-1, Win-1251/1254
│  │  ├─ formatters/     # JSON, HTML/XML, SQL, bracket diagnostics
│  │  ├─ l10n/           # JSON əsaslı lokalizasiya + settings controller
│  │  ├─ models/         # EditorTab, undo, folding, stat
│  │  ├─ services/       # WorkspaceController (I/O, session, SAF)
│  │  ├─ snippets/       # dil template-ləri
│  │  ├─ syntax/         # dil qaydaları + highlighter
│  │  ├─ theme/          # 5 tema + syntax palette
│  │  └─ tools/          # Base64, URL, hash, hex rəng
│  └─ features/          # editor, files, search, preview, diff, settings...
├─ assets/
│  ├─ branding/          # logo və ikonlar
│  └─ l10n/              # az, tr, en, ru JSON
├─ android_overlay/      # adaptiv launcher ikonları + rənglər
├─ docs/
│  ├─ ANALYSIS.md        # tam analiz və bug hesabatı
│  └─ LOCALIZATION_QA.md
├─ scripts/
│  ├─ prepare_android.sh
│  └─ build_apk.sh
├─ test/                  # unit + widget smoke testləri
├─ .github/workflows/build-apk.yml
├─ DISTRIBUTION.md
├─ LICENSE
└─ pubspec.yaml
```

## Lokalizasiya

Bütün mətnlər `assets/l10n/{az,tr,en,ru}.json` fayllarındadır. Hazırda **252 açar** var və dörd dildə açar/placeholder parity tamdır. Terminologiya qərarları və QA qeydləri: [`docs/LOCALIZATION_QA.md`](docs/LOCALIZATION_QA.md).

## Keyfiyyət və məlum məhdudiyyətlər

Tam analiz, aşkar edilmiş problemlər və onların həlli [`docs/ANALYSIS.md`](docs/ANALYSIS.md) faylındadır. Əsas düzəlişlər:

- Sintaksis vurğulaması CSS `#hex`/`//`, C/C++ `#include` və Markdown `#` başlıqlarını düzgün ayırır.
- `DevUtils.toHexString` tam böyük hərfli `#RRGGBB` / `#RRGGBBAA` qaytarır; hex parse CSS `#RRGGBBAA` sırasını dəstəkləyir.
- Fayl açılışında CRLF/CR sətir sonları və UTF-8/UTF-16 BOM/encoding qorunur; saxlayarkən orijinal encoding və sətir sonu tətbiq olunur.
- Path traversal qarşısı alınır: tab adları/fayl adları sanitizasiya olunur, workspace daxilində qalma yoxlanılır, mövcud fayl üzərinə yazılmır.
- Undo/redo, save baseline (dirty tracking), toplu bağlama təsdiqi, sessiya debounce-u və aktiv tabın qorunması düzəldilib.
- Command palette format əmrləri yalnız uyğun dil üçün göstərilir; regex replace capture group və zero-width match-ləri təhlükəsiz emal edir.
- Bütün async UI əməliyyatlarında `mounted` yoxlaması və xəta mesajları var; HTML preview canlı yenilənir və JS konsol logları məhdudlaşdırılıb.
- `flutter analyze`: 0 issue; `flutter test`: 127 test keçir (CI-da build-dən əvvəl işləyir).

Hələ də yalnız real cihazda yoxlanıla bilən sahələr:

- **Folding rejimi**: qatlanmış sətirlər olduqda redaktor rəqib static siyahı kimi göstərilir (redaktə üçün "Unfold all" lazımdır); bu, məlum UX məhdudiyyətidir.
- **Android Open-With/Share intent filtrləri** manifest overlay-dədir, lakin gələn intent/URI-ni tab kimi açan native handler hələ implementasiya olunmayıb.
- **APK build, SAF, WebView, pinch-zoom, share** əməliyyatları bu mühitdə (JDK/Android SDK/cihaz olmadığı üçün) yoxlanılmayıb; CI workflow və real cihaz smoke testi tələb olunur.

## Töhfə

1. Issue açın və ya mövcud issue-nu götürün.
2. Branch yaradın: `git checkout -b fix/qisa-ad`.
3. Dəyişiklikləri kiçik və fokuslu saxlayın; `flutter analyze` və mümkünsə `flutter test` işlədin.
4. Pull request açın və dəyişikliyin nəyi həll etdiyini qısaca yazın.

## Lisenziya

Bu layihə **MIT License** altında yayımlanır. Ətraflı: [`LICENSE`](LICENSE).

---

**STKPad++ Mobile** — IT Club STK üçün hazırlanmışdır. *Texnologiya hər kəs üçün!*
