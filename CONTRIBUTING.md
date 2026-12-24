# Contributing — STKPad++ Mobile

Təşəkkürlər! Layihə IT Club STK (ADNSU nəzdində Sənaye və Texnologiya
Kolleci) tərəfindən açıq mənbə olaraq paylaşılır və töhfələrə açıqdır.

## Quick rules

1. **License** — by contributing you agree your changes are licensed under the
   project's MIT License (see [`LICENSE`](LICENSE)).
2. **No secrets** — never commit keystores, `key.properties`, tokens, real
   user files or personal data. Use fake fixtures in tests.
3. **Offline only** — do not add network permissions, analytics, crash
   reporting, ads or backend calls.
4. **Respect the design system** — use `Theme.of(context).colorScheme`,
   `AppThemeTokens`, `CodeSyntaxPalette`, `AppRadii`; do not hardcode colors
   or oversized radii. Add no new dependency without a clear reason and a
   license entry in `THIRD_PARTY_NOTICES.md`.
5. **Localization** — every user-visible string goes into all four files
   `assets/l10n/{az,tr,en,ru}.json` with identical placeholders. See
   [`docs/LOCALIZATION_QA.md`](docs/LOCALIZATION_QA.md).
6. **Animations** — use motion tokens in `lib/core/theme/app_page_transitions.dart`
   and honour `MediaQuery.disableAnimations` (reduced motion).

## Workflow

```bash
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

1. Fork the repo and create a branch: `git checkout -b fix/short-name`.
2. Keep changes focused; add or update tests for bug fixes and features.
3. Run `flutter analyze --no-pub` (must be clean) and `flutter test --no-pub`.
4. For native/Android changes (`android_overlay/`, `scripts/`), also run the
   CI workflow or `scripts/prepare_android.sh` + `flutter build apk --release`
   locally if you have JDK/Android SDK.
5. Open a pull request describing **what** changed and **how** you tested it.
   Reference any issue it closes.

## Reporting bugs

Include the app version (1.0.0+1 or as shown in About), Android version,
device model, exact steps, expected vs. actual result, and a minimal example
file when relevant. Screenshots are welcome.

## Adding dependencies

Prefer packages already present. If a new package is required:

- check its license is OSI-approved and compatible with MIT,
- add it to `pubspec.yaml`,
- update `THIRD_PARTY_NOTICES.md` with name, version, license and copyright.

## Code of Conduct

All contributors must follow [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).
