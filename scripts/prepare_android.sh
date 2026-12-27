#!/usr/bin/env bash
# Stages a clean source copy into ./build_src and prepares the Android project.
# The repository root is left untouched (android/ is generated inside build_src/).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE_DIR="$ROOT_DIR/build_src"

echo "==> Staging clean source copy into $STAGE_DIR"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR"

shopt -s dotglob
for item in "$ROOT_DIR"/*; do
  name="$(basename "$item")"
  case "$name" in
    build_src|.git|dist|build) continue ;;
  esac
  cp -r "$item" "$STAGE_DIR/"
done
shopt -u dotglob

cd "$STAGE_DIR"

if [ ! -d "android" ]; then
  echo "==> Generating Android/Gradle scaffolding"
  flutter create --platforms=android --org az.edu.adnsu.stk.itclub --project-name stkpad_mobile .
  # `flutter create` drops a template test/widget_test.dart that references
  # the placeholder `MyApp`; the real smoke test lives in
  # test/widget/app_smoke_test.dart, so remove the template.
  if [ -f "test/widget_test.dart" ] && grep -q "MyApp" "test/widget_test.dart"; then
    rm -f test/widget_test.dart
    echo "==> Removed generated template test/widget_test.dart"
  fi
fi

if [ -d "android_overlay/app/src/main/res" ]; then
  echo "==> Applying STKPad++ adaptive launcher icons and brand colors"
  rm -rf android/app/src/main/res/mipmap-*/ic_launcher*.png
  cp -rf android_overlay/app/src/main/res/* android/app/src/main/res/
fi

if [ -d "android_overlay/app/src/main/kotlin" ]; then
  echo "==> Applying SAF + storage permission MainActivity"
  mkdir -p android/app/src/main/kotlin
  cp -rf android_overlay/app/src/main/kotlin/. android/app/src/main/kotlin/
fi

echo "==> Patching AndroidManifest.xml (label, roundIcon, Open-With/Share intent filters)"
PYTHON_BIN="$(command -v python3 || command -v python || true)"
if [ -z "$PYTHON_BIN" ]; then
  echo "python3/python not found; cannot patch AndroidManifest.xml" >&2
  exit 1
fi

"$PYTHON_BIN" - << 'PY'
import re
from pathlib import Path

manifest = Path("android/app/src/main/AndroidManifest.xml")
if manifest.exists():
    txt = manifest.read_text(encoding="utf-8")
    txt = re.sub(r'android:label="[^"]*"', 'android:label="STKPad++"', txt, count=1)
    if 'android:roundIcon=' not in txt:
        txt = txt.replace(
            'android:icon="@mipmap/ic_launcher"',
            'android:icon="@mipmap/ic_launcher"\n        android:roundIcon="@mipmap/ic_launcher_round"',
            1,
        )
    if 'android.intent.action.VIEW' not in txt:
        view_intent = (
            '\n            <intent-filter>'
            '\n                <action android:name="android.intent.action.VIEW" />'
            '\n                <category android:name="android.intent.category.DEFAULT" />'
            '\n                <category android:name="android.intent.category.BROWSABLE" />'
            '\n                <data android:scheme="content" />'
            '\n                <data android:scheme="file" />'
            '\n                <data android:mimeType="text/*" />'
            '\n                <data android:mimeType="application/json" />'
            '\n                <data android:mimeType="application/xml" />'
            '\n                <data android:mimeType="application/javascript" />'
            '\n                <data android:mimeType="application/x-sh" />'
            '\n                <data android:mimeType="application/x-yaml" />'
            '\n                <data android:mimeType="application/octet-stream" />'
            '\n            </intent-filter>'
            '\n            <intent-filter>'
            '\n                <action android:name="android.intent.action.SEND" />'
            '\n                <action android:name="android.intent.action.SEND_MULTIPLE" />'
            '\n                <category android:name="android.intent.category.DEFAULT" />'
            '\n                <data android:mimeType="text/*" />'
            '\n                <data android:mimeType="application/json" />'
            '\n                <data android:mimeType="application/octet-stream" />'
            '\n            </intent-filter>'
            '\n        </activity>'
        )
        txt = txt.replace("</activity>", view_intent, 1)
    if 'android.permission.MANAGE_EXTERNAL_STORAGE' not in txt:
        perms = (
            '\n    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />'
            '\n    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29" />'
            '\n    <uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE" />\n'
        )
        txt = txt.replace('<application', perms + '    <application', 1)
    # Predictive back (Android 13+): Flutter's PopScope handles the gesture.
    if 'android:enableOnBackInvokedCallback' not in txt:
        txt = txt.replace(
            '<application',
            '<application\n        android:enableOnBackInvokedCallback="true"',
            1,
        )
    manifest.write_text(txt, encoding="utf-8")
    print("Updated AndroidManifest.xml label, roundIcon, Open-With intent filters & storage permissions.")
PY

echo "==> Fetching Dart packages"
flutter pub get

echo "==> Ensuring file_picker compileSdk >= 36 (Flutter stable compatibility)"
"$PYTHON_BIN" - << 'PY'
import os
import re
from pathlib import Path

pub_cache = Path.home() / ".pub-cache/hosted/pub.dev"
if pub_cache.exists():
    for d in pub_cache.glob("file_picker-*"):
        for bg in [d / "android/build.gradle", d / "android/build.gradle.kts"]:
            if bg.exists():
                t = bg.read_text(encoding="utf-8")
                nt = re.sub(r'(compileSdk(?:Version)?\s*=?\s*)(3[0-5])\b', r'\g<1>36', t)
                if nt != t:
                    bg.write_text(nt, encoding="utf-8")
                    print(f"Bumped compileSdk to 36 in {bg}")
PY

echo "==> Android project is ready in $STAGE_DIR"
echo "    Build with: bash scripts/build_apk.sh"
