# Third-Party Notices — STKPad++ Mobile

STKPad++ Mobile is released under the MIT License (see [`LICENSE`](LICENSE)).
The application is built with Flutter and uses the open-source packages listed
below. Each package remains under its own license; this file records the
attribution required by those licenses.

Versions reflect `pubspec.lock` at release **1.2.0+3**. Before a release, rerun
`flutter pub deps --no-dev --style=compact` and update this file if any
dependency version changes.

## Direct runtime dependencies

| Package | Version | License | Copyright |
|---|---|---|---|
| `flutter` / `sky_engine` / `flutter_localizations` | Flutter SDK 3.50.4 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `material_ui` | 1.14.0 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `cupertino_ui` | 1.1.8 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `shared_preferences` (+ android, foundation, linux, web, windows, platform_interface) | 2.5.6 / 2.5.5 / 2.6.2 / 2.4.1 / 2.4.3 / 2.4.1 / 2.4.2 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `provider` | 6.1.6 | MIT | Copyright (c) 2019 Remi Rousselet |
| `nested` | 1.0.0 | MIT | Copyright (c) 2019 Remi Rousselet |
| `file_picker` | 10.3.10 | MIT | Copyright (c) 2018 Miguel Ruivo |
| `path_provider` (+ android, foundation, linux, windows, platform_interface) | 2.1.7 / 2.3.2 / 2.6.1 / 2.2.3 / 2.3.1 / 2.1.3 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `flutter_markdown_plus` | 1.1.0 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `markdown` | 7.4.0 | BSD-3-Clause | Copyright 2012, the Dart project authors |
| `webview_flutter` (+ android, wkwebview, platform_interface) | 4.14.1 / 4.14.1 / 3.27.2 / 2.15.1 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `share_plus` (+ platform_interface) | 10.1.4 / 5.0.2 | BSD-3-Clause | Copyright 2017, the Flutter project authors; platform interface: Copyright 2017 The Chromium Authors |
| `crypto` | 3.0.8 | BSD-3-Clause | Copyright 2015, the Dart project authors |
| `intl` | 0.20.3 | BSD-3-Clause | Copyright 2013, the Dart project authors |
| `stkpad_core` (shared pure-Dart core: syntax tokenizer, formatters, encodings, diff, diagnostics) | 1.2.0 (in-repo `packages/stkpad_core`) | MIT | Copyright (c) 2026 IT Club STK (original work); vendors no third-party source |

## Transitive runtime dependencies

These packages are pulled in by the direct dependencies above. Packages marked
“(platform-specific)” are only included on the listed platforms; for the
Android APK the Linux/Windows/macOS/web-only implementations are not compiled.

| Package | Version | License | Copyright |
|---|---|---|---|
| `args` | 2.7.0 | BSD-3-Clause | Copyright 2013, the Dart project authors |
| `characters` | 1.4.1 | BSD-3-Clause | Copyright 2019, the Dart project authors |
| `cli_util` | 0.6.2 | BSD-3-Clause | Copyright 2015, the Dart project authors |
| `clock` | 1.1.3 | Apache-2.0 | Copyright 2013, the Dart project authors |
| `code_assets` | 2.2.0 | BSD-3-Clause | Copyright 2025, the Dart project authors |
| `collection` | 1.19.1 | BSD-3-Clause | Copyright 2015, the Dart project authors |
| `cross_file` | 0.3.5+5 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `dbus` | 0.7.15 | MPL-2.0 | Copyright 2013, the Dart project authors (Linux only) |
| `ffi` | 2.2.0 | BSD-3-Clause | Copyright 2019, the Dart project authors |
| `file` | 7.0.1 | BSD-3-Clause | Copyright 2017, the Dart project authors |
| `fixnum` | 1.1.1 | BSD-3-Clause | Copyright 2014, the Dart project authors |
| `flutter_plugin_android_lifecycle` | 2.0.35 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `flutter_web_plugins` | SDK | BSD-3-Clause | Copyright 2013 The Flutter Authors (web only) |
| `hooks` | 2.2.0 | BSD-3-Clause | Copyright 2025, the Dart project authors |
| `jni` / `jni_flutter` / `jni_util` | 1.3.0 / 1.1.1 / 1.0.1 | BSD-3-Clause | Copyright 2022 / 2026, the Dart project authors |
| `listen` | 1.0.1 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `logging` | 1.3.0 | BSD-3-Clause | Copyright 2013, the Dart project authors |
| `material_color_utilities` | 0.13.0 | Apache-2.0 | Copyright 2021 The Flutter Authors |
| `meta` | 1.19.0 | BSD-3-Clause | Copyright 2016, the Dart project authors |
| `mime` | 2.1.0 | BSD-3-Clause | Copyright 2015, the Dart project authors |
| `objective_c` | 9.6.4 | BSD-3-Clause | Copyright 2024, the Dart project authors (Apple only) |
| `package_config` | 3.0.0 | BSD-3-Clause | Copyright 2019, the Dart project authors |
| `path` | 1.9.1 | BSD-3-Clause | Copyright 2014, the Dart project authors |
| `petitparser` | 7.3.0 | MIT | Copyright (c) 2006-2026 Lukas Renggli |
| `platform` | 3.2.0 | BSD-3-Clause | Copyright 2017, the Dart project authors |
| `plugin_platform_interface` | 2.1.8 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `pub_semver` | 2.2.1 | BSD-3-Clause | Copyright 2014, the Dart project authors |
| `record_use` | 1.1.1 | BSD-3-Clause | Copyright 2024, the Dart project authors |
| `source_span` | 1.10.2 | BSD-3-Clause | Copyright 2014, the Dart project authors |
| `string_scanner` | 1.4.1 | BSD-3-Clause | Copyright 2014, the Dart project authors |
| `term_glyph` | 1.2.2 | BSD-3-Clause | Copyright 2017, the Dart project authors |
| `url_launcher_linux` / `url_launcher_web` / `url_launcher_windows` / `url_launcher_platform_interface` | 3.2.3 / 2.4.3 / 3.1.7 / 2.3.2 | BSD-3-Clause | Copyright 2013 The Flutter Authors (non-Android platform implementations) |
| `uuid` | 4.7.0 | MIT | Copyright (c) 2021 Yulian Kuncheff |
| `vector_math` | 2.4.4 | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `web` | 1.1.2 | BSD-3-Clause | Copyright 2023, the Dart project authors |
| `win32` | 5.15.0 | BSD-3-Clause | Copyright (c) 2024, Halil Durmus (Windows only) |
| `xdg_directories` | 1.1.0 | BSD-3-Clause | Copyright 2013 The Flutter Authors (Linux only) |
| `xml` | 7.2.0 | MIT | Copyright (c) 2006-2026 Lukas Renggli (transitive via `stkpad_core`, used by the XML/HTML scanner) |
| `yaml` | 3.1.4 | MIT | Copyright (c) 2014, the Dart project authors; Copyright (c) 2006, Kirill Simonov (transitive via `stkpad_core`, used by the YAML scanner) |

## Development / test-only dependencies (not shipped in the APK)

| Package | Version | License | Copyright |
|---|---|---|---|
| `flutter_test` / `flutter_lints` / `lints` | SDK / 4.0.0 / 4.0.0 | BSD-3-Clause | Copyright 2013 The Flutter Authors; Copyright 2021, the Dart project authors |
| `path_provider_platform_interface` | 2.1.3 | BSD-3-Clause | Copyright 2013 The Flutter Authors (also a runtime dependency of `path_provider`) |
| `async` / `boolean_selector` / `matcher` / `stream_channel` / `test_api` | 2.13.1 / 2.1.2 / 0.12.20 / 2.1.4 / 0.7.14 | BSD-3-Clause | Copyright 2015 / 2016 / 2014 / 2015 / 2018, the Dart project authors |
| `fake_async` / `stack_trace` | 1.3.3 / 1.12.2 | Apache-2.0 / BSD-3-Clause | Copyright 2018 / 2014, the Dart project authors |
| `leak_tracker` / `leak_tracker_flutter_testing` / `leak_tracker_testing` | 11.0.2 / 3.0.10 / 3.0.2 | BSD-3-Clause | Copyright 2022, the Dart project authors |
| `vm_service` | 15.4.0 | BSD-3-Clause | Copyright 2015, the Dart project authors |

## License texts

### MIT License

```text
Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### BSD 3-Clause License

```text
Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

  * Redistributions of source code must retain the above copyright notice,
    this list of conditions and the following disclaimer.
  * Redistributions in binary form must reproduce the above copyright notice,
    this list of conditions and the following disclaimer in the documentation
    and/or other materials provided with the distribution.
  * Neither the name of the copyright holder nor the names of its contributors
    may be used to endorse or promote products derived from this software
    without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
```

### Apache License 2.0

Applies to `clock`, `fake_async`, `material_color_utilities`. The full license
text is available at <https://www.apache.org/licenses/LICENSE-2.0>. Notice is
preserved: Copyright the Dart project authors / The Flutter Authors.

### Mozilla Public License 2.0

Applies to `dbus` (Linux-only transitive dependency of `file_picker`; not
compiled into the Android APK). The full license text is available at
<https://www.mozilla.org/MPL/2.0/>.

## Brand and trademark notice

- **STKPad++ Mobile**, the STK logo/icon and the tagline *"Texnologiya hər kəs
  üçün!"* are assets of **IT Club STK (Industry and Technology College under
  ASOIU)**. The MIT License covers the source code; it does not grant rights
  to use the club name or logo to imply endorsement of derivative products.
- **Notepad++** is a trademark of its respective owner (Don Ho). STKPad++
  Mobile is an independent project "inspired by Notepad++"; it is not
  affiliated with, sponsored by, or endorsed by the Notepad++ project, and it
  does not include Notepad++ source code or binaries. References in UI text
  and localization are descriptive only.
- **Flutter**, **Dart**, **Android** and **Google Play** are trademarks of
  their respective owners.

## Flutter's bundled notices

Flutter apps also embed a generated `NOTICES` file at build time containing
license text collected from all pub packages. The same notices are available
in-app via **About → Open-source licenses**
(`showLicensePage`, backed by Flutter's `LicenseRegistry`).
