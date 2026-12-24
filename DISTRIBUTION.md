# Distribution Guide — STKPad++ Mobile

This document describes how STKPad++ Mobile is distributed as an open-source project and how release APKs are produced.

## Distribution model

| Channel | What is published | Where |
|---|---|---|
| Source | Full Flutter/Dart source, assets, docs, scripts, CI workflow | This Git repository (root, no `src.zip`) |
| CI preview/release APK | `STKPad++-Mobile-release.apk` artifact (debug-signed, universal) | GitHub Actions run artifacts, 30-day retention |
| Public release | Optional GitHub Release with the CI artifact attached | Create manually from a green CI run if desired |

Binary artifacts (`.apk`, `.aab`, `build/`, `dist/`) are **not committed** to the repository. The canonical source of truth is the source tree itself; `stkpad-src.zip` was removed in favour of a normal open-source layout.

## Versioning

- App version: see `version:` in `pubspec.yaml` (`0.7.1+7` at the time of writing).
- Human-readable build label: `AppBrand.appVersion` and `AppBrand.buildNumber` in `lib/core/constants/app_brand.dart` (keep in sync with `pubspec.yaml`; enforced by `test/l10n/l10n_parity_test.dart` and `test/release/release_docs_test.dart`).
- Before a release, update both values, update `CHANGELOG.md`/`README.md`, and tag the commit (e.g. `v0.7.1`).

## Automated distribution via GitHub Actions

Workflow: `.github/workflows/build-apk.yml`

Triggers:
- push to `main` or `master`;
- manual `workflow_dispatch`.

What it does:
1. Stages a clean copy of the repository into `build_src/`.
2. Scaffolds Android with `flutter create --platforms=android --org az.edu.adnsu.stk.itclub --project-name stkpad_mobile .` if `android/` is absent.
3. Applies `android_overlay` launcher icons/colors and patches `AndroidManifest.xml` (label, round icon, Open-With/Share intent filters).
4. Bumps `file_picker`'s Android `compileSdk` to 36 when needed (Flutter stable compatibility).
5. Runs `flutter pub get`, `flutter analyze --no-pub`, `flutter test --no-pub` and `flutter build apk --release`.
6. Copies the APK to `dist/STKPad++-Mobile-release.apk` on the runner and uploads artifact **`STKPad++-Mobile-Release-APK`**.

Download: repository **Actions** tab → latest successful run → **Artifacts** → `STKPad++-Mobile-Release-APK`.

> CI builds are release-mode but signed with the default Flutter debug keystore because no production keystore is committed. They are suitable for testing/sideloading, not for Play Store submission.

## Local distribution build

Prerequisites: Flutter stable, JDK 21, Android SDK (accepted licenses), `python3` (used by the manifest/compileSdk patch).

```bash
# from repository root
bash scripts/prepare_android.sh
bash scripts/build_apk.sh
```

`scripts/build_apk.sh` runs `flutter build apk --release`, creates `dist/` and copies:

```text
dist/STKPad++-Mobile-release.apk
```

`dist/` is git-ignored. To distribute locally, share that APK (or attach it to a GitHub Release).

## Production signing (optional)

For a Play Store / production-signed build, generate a keystore outside the repository and configure `android/key.properties` after `scripts/prepare_android.sh` creates `android/`:

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=/absolute/path/to/upload-keystore.jks
```

Then add the signing config to `android/app/build.gradle.kts` (or `build.gradle` depending on the Flutter template version). Never commit `key.properties`, `*.jks` or passwords; they are already in `.gitignore`.

## Release checklist

- [ ] `pubspec.yaml` version/build number bumped (current: `0.7.1+7`)
- [ ] `AppBrand.appVersion` / `AppBrand.buildNumber` match
- [ ] `CHANGELOG.md` updated and tagged (e.g. `v0.7.1`)
- [ ] `THIRD_PARTY_NOTICES.md` matches `pubspec.lock` (rerun `flutter pub deps --no-dev --style=compact` if dependencies changed)
- [ ] `PRIVACY.md`, `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `LICENSE` present and current (`test/release/release_docs_test.dart` enforces presence/version)
- [ ] `dart format --output=none --set-exit-if-changed lib` (or `flutter format`)
- [ ] `flutter analyze --no-pub` is clean
- [ ] `flutter test --no-pub` passes (185 unit + widget + release tests)
- [ ] CI workflow is green and `STKPad++-Mobile-Release-APK` artifact downloads
- [ ] Smoke-test on a physical Android device: launch, open file, edit, save, import/export, preview, settings/locale switch
- [ ] Create GitHub Release and attach the APK if a public binary is desired

## Platform notes

- Android workspace path: prefers `/storage/emulated/0/Download/STKPadWorkspace`, automatically falls back to app documents if scoped storage blocks direct writes.
- File import/export uses Android Storage Access Framework (`file_picker`). On non-Android platforms the app currently expects the Android-specific code paths to be adapted.
- No network permission or backend is required; the editor is offline-first.
