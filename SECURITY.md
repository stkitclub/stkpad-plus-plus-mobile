# Security Policy — STKPad++ Mobile

## Supported versions

| Version | Supported |
|---|---|
| 0.7.x (latest) | Yes |
| < 0.7.0 | No (please upgrade) |

## Reporting a vulnerability

Please **do not** open a public issue for security problems.

Report privately by using GitHub's **Security → Report a vulnerability**
(Private Vulnerability Reporting) on the repository, or by contacting the
maintainers of IT Club STK directly. Include:

- app version (shown on the splash screen, in **About**, and in
  `pubspec.yaml`),
- Android version and device model,
- clear reproduction steps,
- impact (e.g. can another app read a file outside the chosen scope?).

We aim to acknowledge within 7 days and to publish a fix or mitigation within
90 days where feasible. Once fixed, we will credit reporters in the release
notes unless you prefer to remain anonymous.

## Scope and threat model

STKPad++ Mobile is an offline editor. Its main security-relevant surfaces are:

- **File access** — `file_picker` / Android Storage Access Framework and the
  native `stkpad/platform` channel (`MainActivity.kt`). Path traversal is
  rejected and writes stay inside the chosen document/workspace scope.
- **Intents** — `ACTION_VIEW`, `ACTION_SEND`, `ACTION_SEND_MULTIPLE` files are
  limited to a configurable maximum incoming size before loading.
- **HTML preview** — rendered in a WebView with no `INTERNET` permission, so
  remote content cannot be loaded. Escape/script behaviour inside preview
  applies to local content you supply yourself.
- **No backend** — there are no API keys, servers, accounts or secrets in the
  repository. Signing keys (`*.jks`, `key.properties`) are git-ignored and
  must never be committed.

Out of scope: attacks requiring a rooted/compromised device, malicious
keyboards with Accessibility access, or social engineering outside the app.

## Handling secrets

Do not paste real keystores, passwords, tokens or private customer files into
issues, PRs or test fixtures. Use fake test data only.
