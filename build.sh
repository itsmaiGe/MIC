#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
BUILD_DIR="${MIC_BUILD_DIR:-/tmp/mic-build}"
STAGE_APP="$BUILD_DIR/MIC.app"
INSTALL_DIR="$HOME/Applications"
INSTALL_APP="$INSTALL_DIR/MIC.app"

rm -rf "$STAGE_APP"
mkdir -p "$STAGE_APP/Contents/MacOS"

cat <<'PLIST' > "$STAGE_APP/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>MIC</string>
    <key>CFBundleExecutable</key>
    <string>MIC</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.MIC</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>MIC</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.2.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>26.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>MIC 仅以只读方式读取小米蓝牙遥控器的标准电量服务（180F/2A19）。</string>
</dict>
</plist>
PLIST

SWIFT_FILES=(
    "$SCRIPT_DIR/Sources/Model.swift"
    "$SCRIPT_DIR/Sources/HIDRemote.swift"
    "$SCRIPT_DIR/Sources/KeyMapper.swift"
    "$SCRIPT_DIR/Sources/Gesture.swift"
    "$SCRIPT_DIR/Sources/Injector.swift"
    "$SCRIPT_DIR/Sources/Battery.swift"
    "$SCRIPT_DIR/Sources/ShortcutRecorder.swift"
    "$SCRIPT_DIR/Sources/RemoteLayout.swift"
    "$SCRIPT_DIR/Sources/RemoteVisualView.swift"
    "$SCRIPT_DIR/Sources/KeyEditorPopover.swift"
    "$SCRIPT_DIR/Sources/KeyMappingColumn.swift"
    "$SCRIPT_DIR/Sources/SettingsView.swift"
    "$SCRIPT_DIR/Sources/App.swift"
)

swiftc -swift-version 5 -O -parse-as-library \
    -framework SwiftUI \
    -framework AppKit \
    -framework ApplicationServices \
    -framework CoreBluetooth \
    -framework IOKit \
    -framework ServiceManagement \
    "${SWIFT_FILES[@]}" \
    -o "$STAGE_APP/Contents/MacOS/MIC"

codesign --force --deep --sign - -r='designated => identifier "com.local.MIC"' "$STAGE_APP"
codesign --verify --deep --strict --verbose=2 "$STAGE_APP"

mkdir -p "$INSTALL_DIR"
rm -rf "$INSTALL_APP"
ditto "$STAGE_APP" "$INSTALL_APP"
codesign --verify --deep --strict "$INSTALL_APP"

echo "已编译、临时签名并安装: $INSTALL_APP"
