# STKPad++ Mobile

**IT Club — ADNSU nəzdində Sənaye və Texnologiya Kolleci (STK, TGT STK)**
> *"Texnologiya hər kəs üçün!"*
>
> Chairman / Lead: **Cahandar Məcidli**

STKPad++ Mobile — Notepad++-dən ilhamlanan, offline işləyən, çoxdilli (AZ / TR / EN / RU) mobil kod redaktoru və yüngül IDE-dir. Flutter ilə yazılıb və Android üçün nəzərdə tutulub.

Layihə artıq `stkpad-src.zip` daxilində deyil: bütün mənbə kodu birbaşa bu repozitoriyanın kökündədir (open-source layout).

## Xüsusiyyətlər

- **Çoxtablı redaktor**: tab yaratma, dəyişmə, pinləmə, sıralama, dublikat, ad dəyişmə, bağlama.
- **17 dil üçün sintaksis vurğulaması və yoxlama**: Python, JavaScript/TypeScript (JSX daxil), HTML, CSS, C/C++, Java, C#, PHP, SQL, JSON, XML, Markdown, YAML, Bash. Tokenizer açar sözləri, sətir/rəy comment-ləri, çoxsətirli/triple string-ləri, ədədləri (hex/bin/oct/float/suffix), tipo/funksiya adlarını, operator/punktuasiyanı, HTML/XML/JSX teq və atributlarını, entity-ləri, JSON/YAML açarlarını, CSS hex rənglərini və vahidlərini, Markdown başlıq/bold/link/sitat siyahılarını, Bash/PHP dəyişənlərini, preprocessor/include sətirlərini və decorator/annotation-ları ayrı-ayrı token kimi rəngləyir. Mötərizə uyğunluğu string/comment/regex daxilindəki mötərizələri saymır; diaqnostika uyğunsuz/qapanmamış mötərizə, qapanmamış string/block comment, HTML comment və Python girinti səhvlərini (gözlənilən blok, artıq girinti, uyğunsuz dedent) sətir/sütunla göstərir. 120 000 simvoldan uzun fayllarda vurğulama caret ətrafındakı sətirə uyğunlaşdırılmış pəncərədə davam edir.
- **Ağıllı redaktə**: avto-indent, bracket/quote auto-close, redaktə edilə bilən kod qatlaması (folding — sətrə toxunanda avtomatik açılır və kursor həmin sətrə qoyulur), sətir nömrələri, word-wrap, pinch-to-zoom.
- **Axtarış və dəyişdirmə**: Regex, böyük/kiçik hərfə həssaslıq, tam söz, bütün açıq tablarda axtarış, canlı highlight.
- **Fayl idarəsi**: Android-də sistem sənəd seçicisi (SAF) ilə orijinal faylı yerində açma/saxlama, lokal workspace (`Download/STKPadWorkspace`, icazə olmadıqda app documents fallback), son fayllar, fayl statistikası.
- **İcazə axını**: ilk açılışda izahedici dialoq, Settings-də “Yaddaşa giriş icazəsi” ekranı; Android 6–10 üçün runtime storage icazəsi, Android 11+ üçün “All files access” ayarları. SAF ilə fayl açma/saxlama heç bir əlavə icazə tələb etmir.
- **Formatlaşdırma və yoxlama**: JSON pretty/minify/validate, HTML/XML format, SQL keyword format, bracket diagnostics + qapanmamış string/comment yoxlaması.
- **Preview**: Markdown və HTML üçün offline preview, split-view, HTML üçün JS console.
- **Developer tools**: Base64, URL encode/decode, SHA-256/SHA-1/MD5, hex color picker.
- **Diff**: iki açıq tab arasında LCS əsaslı sətir-sətir diff.
- **Temalar**: Dark, Light, AMOLED, Monokai, Dracula. Dizayn dili sakit, yüksək kontrastlı “drafting paper / carbon ink” istiqamətindədir: neytral qrafit səthlər, tək vurğu rəngi (cobalt + copper), 6–12 px künclər, nazik 1 px sərhədlər və monospace redaktor tokenləri. Bütün komponent rəngləri `ColorScheme` və `AppThemeTokens` (`ThemeExtension`) vasitəsilə gəlir; ekranlarda hardcoded hex rəng yoxdur.
- **Lokalizasiya**: Azərbaycan, Türk, English, Русский (420 açar, tam parity).
- **Animasiyalı təcrübə**: animasiyalı splash (loqo/ad/şüar/versiya + irəliləyiş), splash → redaktor keçidi, səhifə keçidləri (`PageTransitionsTheme`), tema dəyişikliyi animasiyası, tab və folding/edit keçidləri. `MediaQuery.disableAnimations` (hərəkəti azaltma) tam dəstəklənir. Hərəkət token-ları: `AppMotion`.
- **Session restore**: açıq tablar və redaktə parametrləri `SharedPreferences`-də saxlanılır.
- **Planşet və əlçatanlıq (v1.3, Android)**: 840 px-dən enli ekranlarda redaktorun yanında daimi iş sahəsi paneli (iki panelli planşet düzümü); `PopScope` ilə Android 13+ proqnozlaşdırılan geri jesti — yadda saxlanmamış dəyişiklik yoxdursa sistem geri jesti birbaşa işləyir, varsa "Yadda saxlanmamış dəyişikliklər" dialoqu (Hamısını saxla / İmtina / Ləğv et) açılır; TalkBack üçün tab, bağlama düyməsi, redaktor sahəsi və status pill-ləri üzərində semantik etiketlər; `ACTION_OPEN_DOCUMENT_TREE` ilə SAF qovluq ağacı brauzeri (`SafTreeScreen`, tənbəl açılan qovluqlar, fayllar orijinal SAF URI-ləri ilə açılır).
- **Versiya**: `1.3.0+4` (splash, About və `pubspec.yaml`-da sinxron).
- **1.1 yenilikləri**: edge-to-edge sistem barları + SafeArea, custom toolbar simvolları (əlavə/silmə, prefs-də saxlanma), sistem klaviatura qısayolları və F1 kömək dialoqu, command palette-də ox/Enter naviqasiyası, tab/fayl/son fayl üçün uzun basma menyusu, pill-şəkilli status bar, AppBar loqo plitəsi və `STKPad++` brend yenilənməsi.

## Texnologiyalar

- Flutter (stable) + Material 3 (`material_ui` + `cupertino_ui` compatibility packages)
- `provider`, `shared_preferences`, `file_picker`, `path_provider`
- `flutter_markdown_plus` (maintained fork; əvəz edilmiş `flutter_markdown` əvəzinə), `webview_flutter`, `share_plus`, `crypto`
- Android native kanal: `android_overlay/app/src/main/kotlin/.../MainActivity.kt` (`stkpad/platform` MethodChannel) — SAF sənəd əməliyyatları və yaddaş icazələri (overlay CI və `scripts/prepare_android.sh` tərəfindən `android/`-ə köçürülür)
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
flutter test --no-pub      # 296 test: unit + widget + release hüquqi yoxlamaları
```

Testlər `test/` qovluğundadır: `DevUtils`, `PathUtils`, `SearchReplacer`, `TextEncodingCodec`, formatter-lər (`JsonTools`, `MarkupFormatter`, `SqlFormatter`, `BracketDiagnostics`), sintaksis tokenizer/highlighter (`test/syntax/syntax_tokenizer_test.dart`), `EditorTab`, `line_diff`, `WorkspaceController`, `AppSettingsController`, SAF sənəd/icazə axını (`test/services/saf_document_test.dart`), lokalizasiya parity-si və tam tətbiq smoke widget testi. CI workflow-u (`build-apk.yml`) APK build-dən əvvəl `flutter analyze` və `flutter test` işlədir.

### Fayl açma/saxlama və icazə davranışı (Android)

- **Mövcud faylı açmaq** (`Fayl aç (sistem seçicisi)` / `Fayl aç`): `ACTION_OPEN_DOCUMENT` (`content://` URI) istifadə olunur; `takePersistableUriPermission` ilə icazə daimi saxlanılır. Tab `documentUri` saxlayır, **fayl app-in data qovluğuna kopyalanmır**. `Save` dəyişiklikləri həmin orijinal `content://` URI-yə yazır.
- **Yeni / adsız tab saxlanması**: `ACTION_CREATE_DOCUMENT` ilə istifadəçi özü yer və ad seçir; app öz qovluğuna avtomatik yazmır. `Fərqli saxla (sistem seçicisi)` yeni sənəd yaradır və tabı ona keçirir. Picker ləğv olunarsa tab dəyişməz qalır.
- **Direct workspace** (`Download/STKPadWorkspace`): yalnız əlavə icazə ilə birbaşa yazıla bilər. Android 6–10 üçün `READ/WRITE_EXTERNAL_STORAGE` runtime sorğusu, Android 11+ üçün `MANAGE_EXTERNAL_STORAGE` (“All files access”) ayar ekranı açılır. İcazə verilməsə belə SAF ilə işləmə davam edir.
- **UI**: ilk işə salınmada izahedici `Allow storage access?` dialoqu; `Settings → Yaddaşa giriş icazəsi` ekranında cari status, “İcazə ver” və “Vəziyyəti yenilə” düymələri; status `resumed` olduqda avtomatik yenilənir.
- **Session/rename**: `documentUri` sessiya JSON-da saxlanır və bərpa olunur; rename `DocumentsContract.renameDocument` ilə edilir (provider dəstəkləmirsə ad yalnız tabda dəyişir).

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
5. `v*` teqi (məs. `v1.1.0`) push olunanda həmçinin **GitHub Releases** səhifəsində `STKPad++-Mobile-release.apk` və `SHA256SUMS.txt` faylları ilə release yaradır.

Artifact-ı **Actions → son run → Artifacts**, release-i isə **Releases** bölməsindən yükləmək olar. Mindən əvvəl:

```bash
git tag -a v1.1.0 -m "STKPad++ 1.1.0 (Android)"
git push origin main
git push origin v1.1.0
```

Push etdikdən ~5–10 dəqiqə sonra APK **Releases → STKPad++ 1.1.0 (Android) → Assets** bölməsində hazır olur. Ətraflı: [`DISTRIBUTION.md`](DISTRIBUTION.md).

## Layihə strukturu

```text
.
├─ lib/
│  ├─ main.dart
│  ├─ core/
│  │  ├─ constants/      # brend, rənglər, versiya
│  │  ├─ diff/           # LCS sətir diff
│  │  ├─ encoding/       # UTF-8/16/32, ISO-8859-1, Win-1251/1254
│  │  ├─ formatters/     # JSON, HTML/XML, SQL, bracket diagnostics
│  │  ├─ l10n/           # JSON əsaslı lokalizasiya + settings controller
│  │  ├─ models/         # EditorTab, undo, folding, stat
│  │  ├─ services/       # WorkspaceController (I/O, session, SAF)
│  │  ├─ snippets/       # dil template-ləri
│  │  ├─ syntax/         # dil qaydaları + highlighter
│  │  ├─ theme/          # 5 tema + syntax palette + keçid/hərəkət token-ları
│  │  └─ tools/          # Base64, URL, hash, hex rəng
│  └─ features/          # splash, editor, files, search, preview, diff, about, settings...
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
├─ test/                  # unit + widget smoke + release/leqal testləri
├─ .github/workflows/build-apk.yml
├─ DISTRIBUTION.md
├─ CHANGELOG.md
├─ PRIVACY.md
├─ SECURITY.md
├─ CONTRIBUTING.md
├─ CODE_OF_CONDUCT.md
├─ THIRD_PARTY_NOTICES.md
├─ LICENSE
└─ pubspec.yaml
```

## Lokalizasiya

Bütün mətnlər `assets/l10n/{az,tr,en,ru}.json` fayllarındadır. Hazırda **420 açar** var və dörd dildə açar/placeholder parity tamdır. Terminologiya qərarları və QA qeydləri: [`docs/LOCALIZATION_QA.md`](docs/LOCALIZATION_QA.md).

## Keyfiyyət və məlum məhdudiyyətlər

Tam analiz, aşkar edilmiş problemlər və onların həlli [`docs/ANALYSIS.md`](docs/ANALYSIS.md) faylındadır. Əsas düzəlişlər:

- Sintaksis vurğulaması CSS `#hex`/`//`, C/C++ `#include` və Markdown `#` başlıqlarını düzgün ayırır; genişləndirilmiş tokenizer və yoxlama testləri `test/syntax/syntax_tokenizer_test.dart`-dədir.
- `DevUtils.toHexString` tam böyük hərfli `#RRGGBB` / `#RRGGBBAA` qaytarır; hex parse CSS `#RRGGBBAA` sırasını dəstəkləyir.
- Fayl açılışında CRLF/CR sətir sonları və UTF-8/UTF-16/UTF-32 BOM/encoding qorunur; saxlayarkən orijinal encoding və sətir sonu tətbiq olunur.
- Android "Open with" (VIEW) və "Share" (SEND/SEND_MULTIPLE) intent-ləri native `MainActivity` tərəfindən qəbul edilir, `stkpad/platform` kanalı ilə Dart-a ötürülür və fayl/mətn yeni və ya mövcud tab kimi açılır (soyuq start, resume və işləyən app zamanı).
- Path traversal qarşısı alınır: tab adları/fayl adları sanitizasiya olunur, workspace daxilində qalma yoxlanılır, mövcud fayl üzərinə yazılmır.
- Undo/redo, save baseline (dirty tracking), toplu bağlama təsdiqi, sessiya debounce-u və aktiv tabın qorunması düzəldilib.
- Command palette format əmrləri yalnız uyğun dil üçün göstərilir; regex replace capture group və zero-width match-ləri təhlükəsiz emal edir.
- Bütün async UI əməliyyatlarında `mounted` yoxlaması və xəta mesajları var; HTML preview canlı yenilənir və JS konsol logları məhdudlaşdırılıb.
- Orijinal fayl yerində redaktə: SAF `content://` URI-ləri persistable icazə ilə saxlanılır, `Save` orijinal fayla yazır (app data qovluğuna kopya yoxdur); icazə dialoqu və Settings ekranı əlavə olunub.
- `flutter analyze`: 0 issue; `flutter test`: 296 test keçir (CI-da build-dən əvvəl işləyir).

Hələ də yalnız real cihazda yoxlanıla bilən sahələr:

- **APK build, native SAF/platform kanalı və intent handler, WebView, pinch-zoom, share** bu mühitdə (JDK/Android SDK/cihaz olmadığı üçün) kompilyasiya/real cihazda yoxlanılmayıb; Dart tərəfi fake körpü ilə unit/widget testlərlə əhatə olunub, CI workflow APK-nı build edir.
- **Sintaksis yoxlaması tam parser deyil**: mötərizə/string/comment/regex balansı və Python girintisi yoxlanır, lakin dilin tam qrammatik/semantik analizi (tip yoxlaması, JS ASI və s.) əhatə olunmur.

## Töhfə

1. Issue açın və ya mövcud issue-nu götürün.
2. Branch yaradın: `git checkout -b fix/qisa-ad`.
3. Dəyişiklikləri kiçik və fokuslu saxlayın; `flutter analyze` və mümkünsə `flutter test` işlədin.
4. Pull request açın və dəyişikliyin nəyi həll etdiyini qısaca yazın.

## Lisenziya və hüquqi sənədlər

Bu layihə **MIT License** altında açıq mənbə olaraq yayımlanır. Ətraflı:
[`LICENSE`](LICENSE).

Yayımdan əvvəl və açıq paylaşım üçün vacib sənədlər:

- [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) — bütün runtime və test
  asılılıqlarının versiyaları, lisenziyaları və müəllif hüquqları; MIT/BSD
  mətnləri, Apache-2.0/MPL-2.0 istinadları, Flutter `NOTICES` qeydi.
- [`PRIVACY.md`](PRIVACY.md) — məxfilik siyasəti: heç bir məlumat toplanmır,
  `INTERNET` icazəsi yoxdur, telemetriya/analitika/reklam yoxdur; bütün
  fayllar və parametrlər yalnız cihazda qalır.
- [`SECURITY.md`](SECURITY.md) — zəifliklərin gizli bildirilməsi və təhlükə
  modeli.
- [`CONTRIBUTING.md`](CONTRIBUTING.md) və
  [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) — töhfə qaydaları və davranış
  kodeksi.
- [`CHANGELOG.md`](CHANGELOG.md) — 1.1.0 buraxılış qeydləri.
- [`DISTRIBUTION.md`](DISTRIBUTION.md) — yayım modeli, APK build və release
  checklist-i.

**Brend və əmtəə nişanı qeydi:** **STKPad++ Mobile** adı, loqosu/ikonu və
*"Texnologiya hər kəs üçün!"* şüarı **IT Club STK (ADNSU nəzdində Sənaye və
Texnologiya Kolleci)**-nə məxsusdur; MIT lisenziyası mənbə kodunu əhatə edir,
klub adı/loqosundan təsdiq təəssüratı yaradan istifadə hüququ vermir.
**Notepad++** öz sahibinin (Don Ho) əmtəə nişanıdır; STKPad++ Mobile
Notepad++-dan ilhamlanmış müstəqil layihədir, onunla əlaqəli deyil və
Notepad++ kodu/binarlarını ehtiva etmir.

Açıq mənbə lisenziyaları tətbiqin içində də mövcuddur: **About → Açıq mənbə
lisenziyaları** (`showLicensePage`).

İcma və hüquqi sənədlər, eləcə də versiya/leqal yoxlamaları `test/release/`
altındakı avtomatik testlərlə qorunur.

---

**STKPad++ Mobile** — IT Club STK üçün hazırlanmışdır. *Texnologiya hər kəs üçün!*
