#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_BUNDLE="${1:-$SCRIPT_DIR/MICAudio.driver}"
STAGE_DIR="$(mktemp -d /tmp/mic-driver-build.XXXXXX)"
trap 'rm -rf "$STAGE_DIR"' EXIT

STAGE_BUNDLE="$STAGE_DIR/MICAudio.driver"
mkdir -p "$STAGE_BUNDLE/Contents/MacOS"

clang -O2 -bundle \
  -Wno-format-extra-args \
  -DkDriver_Name='"MICAudio"' \
  -DkDevice_Name='"MIC 遥控器"' \
  -DkManufacturer_Name='"MIC"' \
  -DkPlugIn_BundleID='"com.local.MICAudio"' \
  -DkNumber_Of_Channels=2 \
  -framework CoreAudio \
  -framework CoreFoundation \
  -framework Accelerate \
  "$SCRIPT_DIR/BlackHole.c" \
  -o "$STAGE_BUNDLE/Contents/MacOS/MICAudio"

cp "$SCRIPT_DIR/Info.plist" "$STAGE_BUNDLE/Contents/Info.plist"
chmod -R a+rX "$STAGE_BUNDLE"
codesign --force --sign - "$STAGE_BUNDLE"
codesign --verify --deep --strict "$STAGE_BUNDLE"

rm -rf "$OUT_BUNDLE"
mkdir -p "$(dirname "$OUT_BUNDLE")"
ditto "$STAGE_BUNDLE" "$OUT_BUNDLE"
echo "已编译虚拟麦克风驱动: $OUT_BUNDLE"
