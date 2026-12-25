# STKPad++ Mobile — Code Analysis & Resolution Report

Date: 2026-12-24 (updated after fixes)
Scope: original static review of the former `stkpad-src.zip` contents, now fixed and verified against the extracted
open-source repository.

## Verification performed

Environment: Windows, Flutter **stable 3.50.4** (Dart bundled), no JDK/Android SDK/git available locally.

| Check | Result |
|---|---|
| `flutter analyze --no-pub --suppress-analytics` | **No issues found** |
| `flutter test --no-pub --suppress-analytics` | **189 tests passed** (unit + widget tests incl. app smoke, animation/splash, release/legal checks) |
| Localization parity (`test/l10n/l10n_parity_test.dart`) | 322 keys in `az/en/ru/tr`, 0 missing, 0 empty, 0 placeholder mismatch, every `tr()` key in `lib/` exists |
| Version | `pubspec.yaml` `1.1.0+2`, `AppBrand.appVersion = '1.1.0'`, `AppBrand.buildNumber = 2`, `CHANGELOG.md` `[1.1.0]` — enforced by tests |
| Release/legal docs | `LICENSE` (MIT), `PRIVACY.md`, `THIRD_PARTY_NOTICES.md`, `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `CHANGELOG.md` present; every direct dependency listed in notices; no `INTERNET` permission injected — enforced by `test/release/release_docs_test.dart` |
| Android APK build / device smoke | **Not run locally** (no JDK/Android SDK/git/device). CI workflow runs analyze + test before `flutter build apk --release`. |

Dependency migration required for Flutter 3.50: imports use `material_ui` / `cupertino_ui`, and the discontinued
`flutter_markdown` was replaced with `flutter_markdown_plus`.

---

## 1. High-severity findings

| ID | Finding | Status | Resolution / evidence |
|---|---|---|---|
| H1 | CSS `#hex`/`//` and C/C++ `#` treated as comments; comment syntax not language-specific | **Fixed** | `language_spec.dart` exposes `lineCommentPrefix`, `usesHashLineComment`, `usesSlashBlockComment`, `usesHtmlComments`; `syntax_highlighter.dart` uses `isLineCommentToken` / `isBlockCommentToken` (CSS only `/* */`, C/C++ `#` as preprocessor, Markdown `#` only at line start). Covered by `test/syntax/syntax_test.dart`. |
| H2 | `DevUtils.toHexString` upper-cased only the blue channel | **Fixed** | Whole RGB / RGBA string is upper-cased; alpha preserved (`#RRGGBBAA`); `parseHexColor` accepts CSS `#RGB`, `#RRGGBB`, `#RRGGBBAA`. Tests in `test/tools/dev_utils_test.dart`. |
| H3 | Line ending (CRLF/CR) lost when opening local files | **Fixed** | `openLocalFile` and `importViaSaf` detect line ending from raw decoded text before normalizing; `saveTab` re-applies the tab's `lineEnding`. Tested in `test/services/workspace_controller_test.dart` (UTF-16LE + CRLF roundtrip). |
| H4 | Folding mode disables editing; stale fold indices survive edits | **Fixed** | Fold state is cleared on every content mutation, undo/redo, language change and `replaceText`; fold detection is cached; gutter is non-scrollable and synced with the editor. The folded view is now editable: tapping any line (or the header "Edit" action) unfolds and places the caret on that line while keeping the keyboard toolbar available; "Unfold all" remains for bulk expansion. |
| H5 | Command palette formatters run on any language | **Fixed** | Palette entries for JSON / HTML-XML / SQL are shown only for matching languages and each handler early-returns for other languages or read-only tabs. |
| H6 | Regex replace wrong for captures/lookaround/zero-width; stale highlights | **Fixed** | New pure helper `lib/core/tools/search_replacer.dart`: `$1..$99`, `$&`, `$0`, `${name}`, `$$`, one-pass `replaceAllMapped`, zero-width matches skipped. `find_replace_sheet.dart` replaces by offsets, cancels zero-width anchors, clears all highlights after replace-all/invalid regex, and jumps to the next match. Covered by `test/tools/search_replacer_test.dart`. |
| H7 | Android Open-With/Share intent filters declared but never handled | **Fixed** | `MainActivity` handles `ACTION_VIEW`, `ACTION_SEND` (stream URI or `EXTRA_TEXT`) and `ACTION_SEND_MULTIPLE` in `onCreate` and `onNewIntent`, queues URIs/text and notifies Dart via `incomingAvailable`; `SafBridge.consumeIncomingDocuments()` / `setIncomingDocumentHandler()` and `WorkspaceController` open the document as a tab (or reuse an existing tab for the same URI), persist URI permission and support plain-text shares as unsaved tabs. Editor drains incoming intents on startup, resume and warm notifications. Manifest overlay also advertises `SEND_MULTIPLE` and `application/json`/`application/octet-stream`. Covered by fake-bridge tests in `test/services/saf_document_test.dart`. |
| H8 | Session persisted synchronously on every keystroke with races | **Fixed** | `WorkspaceController.persistSession` is debounced (450 ms) and serialized (`_writing` / `_writePending` loop); active tab id stored by id; errors guarded. |
| H9 | Bulk close silently discarded unsaved tabs | **Fixed** | `TabBarStrip` asks for confirmation before close-others/close-saved/close-all (with save-all / discard / cancel); single-tab close also confirms. |
| H10 | Active tab corrupted on close; untitled name collisions after restore | **Fixed** | `closeTab`/`reorderTab` preserve active tab by id; restored `untitled_N` names advance `_untitledCounter`; `_nextId` is independent. Tested in `test/services/workspace_controller_test.dart`. |
| H11 | Opened files ended up in app-private data; Save did not update the original file | **Fixed** | `EditorTab.documentUri` stores the Android SAF `content://` URI (persisted in session JSON). `SafBridge` + native `stkpad/platform` channel (`openDocument` / `createDocument` / `readDocument` / `writeDocument` / `renameDocument`) keep persistable read/write URI permission. `saveTab` writes back to the original URI in place; untitled tabs open the system `ACTION_CREATE_DOCUMENT` picker instead of auto-saving in the app folder; rename, reopen-with-encoding, recents and session restore understand URIs. Tests: `test/services/saf_document_test.dart`. |
| H12 | Syntax highlighting/diagnostics were shallow (few token kinds, brackets counted inside comments/strings, unclosed quotes/comments not reported) | **Fixed** | New pure tokenizer `lib/core/syntax/syntax_tokenizer.dart` (`SyntaxTokenKind`: comment, keyword, string, number, typeName, functionName, operator, tag, attribute, key, variable, heading, bold, link) with a per-language cached combined lexer; comments/strings matched in the same pass so markers inside strings stay strings; JS/TS comparisons/generics are not misread as JSX; CSS selectors/hex/units, JSON/YAML keys, Markdown constructs, Python triple/f-strings, C preprocessor/includes, PHP tags/attributes, Bash variables handled. `SyntaxHighlightingController` uses token-aware bracket matching, live search overlay and safe overlap handling; files over 120k chars keep highlighting in a line-aligned window around the caret instead of falling back to plain text. `BracketDiagnostics` reports unterminated strings, Python triple quotes, block comments, HTML comments and Python indentation errors (expected block, unexpected indent, mismatched dedent); JS/TS regex literals (`/\)/`) are skipped so their brackets/strings do not cause false positives; HTML text apostrophes are not flagged. Tests: `test/syntax/syntax_tokenizer_test.dart`, `test/formatters/code_formatters_test.dart`. |

---

## 2. Medium-severity findings

| ID | Finding | Status | Resolution |
|---|---|---|---|
| M1 | Status bar / gutter not updated on cursor movement | **Fixed** | `EditorScreen` listens to the active tab controller and rebuilds on selection changes; goto-line and find/replace jumps trigger updates. |
| M2 | `_lastObservedText` stale after programmatic edits | **Fixed** | All mutation paths go through `_afterMutation` / update `_lastObservedText` (find/replace, preview, DevTools, palette, toolbar, snippets, encoding picker). |
| M3 | Preview split edits not persisted; HTML not live; console/mounted issues | **Fixed** | `PreviewScreen` accepts optional `workspace`, debounces HTML reload (500 ms), persists + notifies on split edits, guards channels with `mounted`, caps console logs (300), and injects the hook after `<head ...>`, `</head>`, `<html>` or doctype. |
| M4 | File browser async safety and path traversal | **Fixed** | `PathUtils` validates names (rejects separators, `..`, reserved Windows names, illegal chars), checks workspace containment, and `file_browser_screen.dart` adds mounted guards, try/catch + error snackbars, overwrite checks on rename, and missing-recent feedback. |
| M5 | Path traversal / overwrite in `saveTab`; rename desync | **Fixed** | `saveTab` sanitizes titles, creates parents, avoids overwriting other tabs' files and existing files (`name_2.ext`); `renameTab` renames the backing file, updates `filePath`, refuses to overwrite existing paths and refreshes language/recent list. Tested. |
| M6 | Comment/indent/case/sort edit bugs; dirty tracking | **Fixed** | `toggleComment` handles indentation, CSS/HTML/XML/Markdown block comments, excludes next line when selection ends at column 0; `indentSelection` shifts selection offsets; no-op operations do not dirty the tab; undo/redo restore dirty state against saved baseline; `markSaved` tracks content/encoding/line ending. Tested in `test/models/editor_tab_test.dart`. |
| M7 | Undo/redo/palette/DevTools/toolbar edits not persisted | **Fixed** | Central `_afterMutation(tab, ws)` updates snapshot, schedules session persistence and notifies UI for all these paths. |
| M8 | Encoding edge cases | **Fixed** | BOM-less UTF-16 LE/BE heuristic added; undefined Win-1251/1254 bytes decode to U+FFFD; invalid UTF-8 degrades safely; UTF-32 LE/BE added to `AppEncoding` / `TextEncodingCodec` with BOM encode/decode, BOM detection (checked before UTF-16 LE) and a BOM-less heuristic; UTF-32 code points are encoded from runes and invalid/surrogate values decode to U+FFFD. Reopen-with-encoding now awaits and catches errors in UI. |
| M9 | Settings robustness / slider persistence on every tick | **Fixed** | `snapTabSize` maps values to `[2, 4, 8]`; `loadSaved` clamps and guards corrupted values with try/catch; font-size persistence is debounced 250 ms; setters early-return on no-op. Tested in `test/l10n/app_settings_controller_test.dart`. |
| M10 | Localization docs stale; hardcoded/version strings | **Fixed** | `docs/LOCALIZATION_QA.md` updated; JSON snippet version now uses `AppBrand.appVersion`; l10n parity/usage test added. Proper-noun labels (`Ln/Col`, `UTF-8`, language badges, channel letters) remain intentionally untranslated. |
| M11 | DevTools recomputed hashes on every rebuild; color/alpha handling; silent no-ops | **Fixed** | Hash and color detection cached by input; read-only replace and clipboard failure now show feedback; color parsing/formatting per H2. |
| M12 | Formatter correctness | **Fixed (best-effort formatters)** | `SqlFormatter`: added JOIN/ON/UNION/INSERT/UPDATE/DELETE/VALUES/SET clause breaks without trailing spaces before breaks, SQL `''` and `""` escapes, comments preserved. `MarkupFormatter`: trailing newline normalized, quoted `>` handling, raw script/style preserved. `BracketDiagnostics`: SQL doubled quotes, Python triple-quoted strings, HTML comments, C preprocessor and CSS `#hex` handled. `JsonTools.prettyPrint` uses `settings.tabSize` from the editor. Tests in `test/formatters/code_formatters_test.dart`. |
| M13 | Editor scroll/layout/fold performance | **Fixed** | Gutter uses `NeverScrollableScrollPhysics`; fold blocks cached per text/language; non-wrap width now grows with the longest line instead of a fixed 1400 px; status bar uses `Expanded`/ellipsis to avoid overflow. Large files (>120k chars) no longer lose highlighting: `buildTextSpan` tokenizes a line-aligned window (±60k chars around the caret) and renders the rest as plain text, bounding span count while keeping colors near the edit position. |
| M14 | Smart newline duplication, type-over closing chars, `replaceText` history | **Fixed (behavior) / documented (helper)** | Typing over an existing closing bracket/quote now skips it instead of duplicating; `replaceText(markDirty: false)` resets undo history and saved baseline. `EditorTab.handleSmartNewline` is kept as a tested model-level helper; the editor's live handler keeps an equivalent inline path because it reacts inside the TextField listener to avoid duplicate history snapshots. |
| M15 | App never asked for needed storage permissions via UI | **Fixed** | `StoragePermissionsScreen` (Settings → storage access) and first-launch explainer dialog `showStoragePermissionPrompt`; `StorageAccessStatus` distinguishes Android 6–10 runtime `READ/WRITE_EXTERNAL_STORAGE` from Android 11+ `MANAGE_EXTERNAL_STORAGE` (“All files access”), refreshes on app resume and reports granted/denied state. Manifest permissions are added by CI/`prepare_android.sh`; SAF document flows need no broad permission. Strings localized in all four locales. |

---

## 3. Build / CI / repository findings

| ID | Finding | Status | Resolution |
|---|---|---|---|
| B1 | Zip-dependent repository layout | **Fixed** | Source lives at repo root; `stkpad-src.zip` removed; README/DISTRIBUTION/workflow updated. |
| B2 | `android/` absent; manifest overlay only in CI | **Documented** | `scripts/prepare_android.sh` and CI generate Android scaffolding and apply overlay/manifest patches; documented in README/DISTRIBUTION. |
| B3 | Workflow lacked analysis/test gate; narrow plugin patch | **Fixed (gate) / documented (patch)** | CI now runs `flutter analyze --no-pub` and `flutter test --no-pub` before building. `flutter create` scaffolds a placeholder `test/widget_test.dart` referencing `MyApp`, which broke the analyze gate; the CI step and `scripts/prepare_android.sh` now remove that generated template (only when it contains `MyApp`) while keeping the real `test/widget/app_smoke_test.dart`. The plugin `compileSdk` bump currently targets `file_picker`; if other plugins need it on a future Flutter stable, broaden the script as documented. |
| B4 | SDK/dependency constraints mismatch | **Partially fixed** | Deprecated `flutter_markdown` replaced with `flutter_markdown_plus`; UI packages migrated to `material_ui` / `cupertino_ui` for Flutter 3.50. `pubspec.yaml` still declares `sdk: ">=3.3.0 <4.0.0"` while the code needs Dart 3.6+/recent Flutter; README states the real requirement. |
| B5 | Action tags valid | No change needed | — |
| B6 | Version inconsistencies | **Fixed** | `pubspec.yaml` `1.1.0+2`, `AppBrand.appVersion = '1.1.0'`, `AppBrand.buildNumber = 2`, JSON snippet uses `AppBrand.appVersion`, `CHANGELOG.md` has `[1.1.0]`; tests assert consistency. |
| B7 | Android overlay only shipped resources; no native Kotlin source | **Fixed** | `android_overlay/app/src/main/kotlin/az/edu/adnsu/stk/itclub/stkpad_mobile/MainActivity.kt` hosts the `stkpad/platform` MethodChannel. CI and `scripts/prepare_android.sh` copy the Kotlin overlay (overwriting Flutter's template `MainActivity`) and inject the storage `uses-permission` entries into the manifest. |

---

## 4. Tests added (`test/`)

- `test/tools/dev_utils_test.dart` — Base64/URL roundtrips, hash digests, hex color parse/format/find.
- `test/tools/path_utils_test.dart` — name validation, sanitization, traversal-safe normalization/containment.
- `test/tools/search_replacer_test.dart` — capture expansion, zero-width and lookahead handling.
- `test/encoding/text_encodings_test.dart` — UTF-8/BOM, UTF-16 LE/BE, UTF-32 LE/BE (BOM + BOM-less heuristic), ISO-8859-1, Win-1251/1254, undefined bytes, BOM-less heuristic.
- `test/formatters/code_formatters_test.dart` — JSON, markup, SQL formatters and bracket/string/comment/regex/Python-indent diagnostics.
- `test/syntax/syntax_test.dart` — comment metadata, `isLineCommentToken`, `isBlockCommentToken`, language detection/key roundtrip.
- `test/syntax/syntax_tokenizer_test.dart` — tokenizer coverage invariants for all 17 languages, per-language token classification (JS/TS incl. JSX vs generics, Python, C/C++, HTML, CSS, JSON, YAML, SQL, Markdown, Bash, PHP), palette colors, token-aware bracket matching, search highlight overlay, large-file windowed highlighting.
- `test/models/editor_tab_test.dart` — undo/redo, dirty baseline, comments, indent, sort/trim/case, folding, smart newline, stats, session JSON.
- `test/diff/line_diff_test.dart` — LCS diff, whitespace mode, large-file fallback.
- `test/services/workspace_controller_test.dart` — line-ending/encoding roundtrip, non-clobbering save, sanitized paths, session restore, close/rename/convert/reopen.
- `test/services/saf_document_test.dart` — SAF open/save-in-place, create-destination for untitled tabs, cancelled picker, save-as, URI reuse/rename/reopen/session restore, Open-With/Share incoming documents (URI, duplicate URI, plain text, unreadable URI), storage status and permission screen widget tests.
- `test/l10n/l10n_parity_test.dart` — key/placeholder parity, usage coverage, enum l10n keys, snippets/brand consistency.
- `test/l10n/app_settings_controller_test.dart` — clamping/snapping, corrupt prefs, setter behavior, debounced persistence.
- `test/widget/app_smoke_test.dart` — boots `STKPadApp`, renders editor/status bar, opens main menu without exceptions.

## 5. Remaining open items / limitations

1. **Hardware/device verification**: APK build, native `MainActivity` SAF/permission/intent channel, WebView JS console, pinch-zoom, share sheet, and real keyboard behavior were not executed in this environment (no JDK/Android SDK/device/git). The Dart SAF/permission/incoming-intent logic is covered by unit/widget tests with a fake bridge; the CI workflow is set up to analyze, test and build the APK.
2. **Syntax validation is not a full parser**: bracket/string/comment/regex balance and Python indentation are checked, but full grammar/semantic validation (type checking, JS ASI, etc.) is out of scope.

---

## 6. Visual design / theme system

- **Direction**: quiet, high-contrast developer-tool aesthetic — neutral graphite/carbon surfaces with a single accent family (cobalt signal for Dark/Light/AMOLED, lime/cyan/orange for Monokai, cyan/orange/green for Dracula). No violet/lavender chrome, no generic Material default blue, no oversized rounded cards.
- **Tokens**: `lib/core/theme/app_themes.dart` defines `AppRadii` (6/8/12/16), `CodeSyntaxPalette` and `AppThemeTokens` (`ThemeExtension`) for toolbar keys, active tab, badges, fold banner, diff add/remove, success/warning and logo plate. All five themes implement the full semantic `ColorScheme` (`surfaceContainer*`, `onSurfaceVariant`, `outline`/`outlineVariant`, `errorContainer` etc.).
- **Component themes**: AppBar (flat, 1 px bottom rule), Card (border, zero elevation), Chip (rectangular 6 px), InputDecoration, Filled/Text/Outlined/Icon buttons, ListTile, BottomSheet, Dialog, PopupMenu, SnackBar, Switch, Slider, Tooltip, Scrollbar, ProgressIndicator and a consistent typography scale with tighter tracking for headings.
- **Cleanup**: hardcoded colors removed from `dev_toolbar.dart`, `tab_bar_strip.dart`, `about_screen.dart`, `diff_screen.dart`, `dev_tools_sheet.dart` (except semantic RGB channel slider tones), `preview_screen.dart`, `editor_screen.dart` and `syntax_highlighter.dart`. `AppBrand` keeps only identity/logo/locale metadata; legacy navy/brightBlue palette constants are no longer referenced by UI code.
