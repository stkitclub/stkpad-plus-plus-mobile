# Privacy Policy — STKPad++ Mobile

**Last updated:** 2026-12-25 · **Applies to:** version 1.0.0 and later

STKPad++ Mobile is an offline code and text editor developed by **IT Club STK
(Industry and Technology College under ASOIU)**. This policy explains what
data the app handles and why. The short version: **the app does not collect,
transmit or sell any personal data, and it has no network access.**

## 1. Data we collect

**None.** STKPad++ Mobile has no user accounts, no sign-in, no analytics, no
crash reporting, no advertising SDK and no telemetry of any kind. The app
does not request the Android `INTERNET` permission, so it cannot send your
files, keystrokes or usage information anywhere.

## 2. Data stored on your device

The app only stores data locally on your device, in order to do its job:

| Data | Where it lives | Why |
|---|---|---|
| Open tabs, unsaved buffers, recent files, workspace notes | App-private storage and the workspace folder you choose (`Download/STKPadWorkspace` by default, or app documents if direct storage is unavailable) | Restore your session and let you reopen files |
| Settings (language, theme, font size, tab size, word-wrap, auto-indent, etc.) | Android `SharedPreferences` (app-private) | Remember your preferences |
| SAF document URIs and their persisted permission grants | Android system + app-private session file | Re-open and **save in place** to the exact file you picked |

Files you open through Android's document picker (Storage Access Framework)
are **not copied** into the app's private folder. Saving writes back to the
file you selected. You can delete the app's local data at any time by
clearing the app's storage in Android Settings or uninstalling the app.

## 3. Permissions

| Permission | When it is requested | What it is used for |
|---|---|---|
| Android Storage Access Framework access (per-document, no runtime prompt) | When you pick a file or folder via the system picker | Open and save documents in place |
| `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` (Android 6–10, maxSdkVersion 29/32) | Optional prompt on first launch or from **Settings → Storage access** | Direct read/write of the workspace folder |
| `MANAGE_EXTERNAL_STORAGE` (Android 11+) | Optional, opens Android's "All files access" settings screen | Same as above; the app works via SAF if you decline |
| Open-With / Share intents | Only when another app sends a file/text to STKPad++ | Open the shared file/text in a tab |

Permissions are requested only through visible UI and only when you choose to
use the direct-workspace feature. Declining them does not prevent you from
using the editor with the system file picker.

## 4. Third-party services and libraries

The app bundles open-source Flutter/Android libraries (see
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)), none of which are
configured to collect analytics or contact a backend. The built-in Markdown
and HTML preview runs inside `webview_flutter` using local content only; with
no `INTERNET` permission the WebView cannot load remote URLs. Viewing an
external link, if a link is ever tapped, is handled by your system browser
outside this app and subject to that browser's own policy.

## 5. Children's privacy

The app is suitable for students and general audiences and collects no data
from anyone, including children under 13/16.

## 6. Security

Files remain on your device and are processed locally. Android's app sandbox
and scoped storage protect other apps from your private data. If you discover
a security issue, please follow [`SECURITY.md`](SECURITY.md).

## 7. Changes to this policy

Any change will be published in this file and in [`CHANGELOG.md`](CHANGELOG.md).
Because the app collects no data, we do not expect material changes.

## 8. Contact

- Issue tracker: the **Issues** tab of the GitHub repository this project is
  hosted in (link shown in the app's **About** screen)
- Maintainer: IT Club STK — ADNSU nəzdində Sənaye və Texnologiya Kolleci

For Google Play's public privacy-policy URL requirement, publish this file at
a stable public HTTPS address (for example GitHub Pages or the repository's
published site) and use that URL in Play Console.

---

**Qısa Azərbaycanca xülasə:** STKPad++ Mobile heç bir şəxsi məlumat
toplamır, internet icazəsi istəmir və heç bir telemetriya/analitika göndərmir.
Bütün fayllar və parametrlər yalnız cihazınızda qalır.
