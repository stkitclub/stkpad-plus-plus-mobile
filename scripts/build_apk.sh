#!/usr/bin/env bash
# Builds a release APK in ./build_src and copies it to ./dist.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE_DIR="$ROOT_DIR/build_src"

bash "$ROOT_DIR/scripts/prepare_android.sh"

cd "$STAGE_DIR"
echo "==> Building release APK"
flutter build apk --release

mkdir -p "$ROOT_DIR/dist"
OUT="$ROOT_DIR/dist/STKPad++-Mobile-release.apk"
cp "$STAGE_DIR/build/app/outputs/flutter-apk/app-release.apk" "$OUT"

echo "==> APK ready: $OUT"
ls -lh "$OUT"
