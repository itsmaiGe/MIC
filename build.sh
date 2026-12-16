#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
BUILD_DIR="$(mktemp -d /tmp/mic-build.XXXXXX)"
trap 'rm -rf "$BUILD_DIR"' EXIT

STAGE_APP="$BUILD_DIR/MIC.app"
INSTALL_DIR="/Applications"
INSTALL_APP="$INSTALL_DIR/MIC.app"
LEGACY_APP="$HOME/Applications/MIC.app"
STAGING_INSTALL="$INSTALL_DIR/.MIC.app.new.$$"

mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"

if [[ -f "$SCRIPT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$SCRIPT_DIR/Resources/AppIcon.icns" "$STAGE_APP/Contents/Resources/AppIcon.icns"
fi

if [[ -x "$SCRIPT_DIR/Driver/build-driver.sh" ]]; then
    "$SCRIPT_DIR/Driver/build-driver.sh" "$STAGE_APP/Contents/Resources/MICAudio.driver" >/dev/null
fi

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
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.MIC</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>MIC</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.4.0</string>
    <key>CFBundleVersion</key>
    <string>6</string>
    <key>LSMinimumSystemVersion</key>
    <string>27.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>MIC 通过蓝牙读取小米遥控器电量并接收遥控器麦克风语音流（ATVV）。</string>
</dict>
</plist>
PLIST

SWIFT_FILES=(
    "$SCRIPT_DIR/Sources/Model.swift"
    "$SCRIPT_DIR/Sources/HIDRemote.swift"
    "$SCRIPT_DIR/Sources/KeyMapper.swift"
    "$SCRIPT_DIR/Sources/Gesture.swift"
    "$SCRIPT_DIR/Sources/Injector.swift"
    "$SCRIPT_DIR/Sources/RemoteBLEBridge.swift"
    "$SCRIPT_DIR/Sources/VoiceAudioBridge.swift"
    "$SCRIPT_DIR/Sources/ShortcutRecorder.swift"
    "$SCRIPT_DIR/Sources/RemoteLayout.swift"
    "$SCRIPT_DIR/Sources/RemoteVisualView.swift"
    "$SCRIPT_DIR/Sources/StatusBarIcon.swift"
    "$SCRIPT_DIR/Sources/KeyEditorPopover.swift"
    "$SCRIPT_DIR/Sources/SettingsView.swift"
    "$SCRIPT_DIR/Sources/App.swift"
)

swiftc -swift-version 5 -O -parse-as-library \
    -framework SwiftUI \
    -framework AppKit \
    -framework ApplicationServices \
    -framework AudioToolbox \
    -framework CoreAudio \
    -framework CoreBluetooth \
    -framework IOKit \
    -framework QuartzCore \
    -framework ServiceManagement \
    "${SWIFT_FILES[@]}" \
    -o "$STAGE_APP/Contents/MacOS/MIC"

codesign --force --sign - "$STAGE_APP"
codesign --verify --strict --verbose=2 "$STAGE_APP"

mkdir -p "$INSTALL_DIR"
rm -rf "$STAGING_INSTALL"
ditto "$STAGE_APP" "$STAGING_INSTALL"
codesign --verify --strict "$STAGING_INSTALL"

if pgrep -x MIC >/dev/null 2>&1; then
    pkill -x MIC || true
    sleep 0.4
fi

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

if [[ -d "$LEGACY_APP" ]]; then
    if [[ -x "$LSREGISTER" ]]; then
        "$LSREGISTER" -u "$LEGACY_APP" >/dev/null 2>&1 || true
    fi
    rm -rf "$LEGACY_APP"
fi

rm -rf "$INSTALL_APP"
mv "$STAGING_INSTALL" "$INSTALL_APP"
chmod -R a+rX "$INSTALL_APP"
touch "$INSTALL_APP"
codesign --verify --strict "$INSTALL_APP"

if [[ -x "$LSREGISTER" ]]; then
    "$LSREGISTER" -f "$INSTALL_APP" >/dev/null 2>&1 || true
fi
mdimport "$INSTALL_APP" >/dev/null 2>&1 || true

# 清理旧版遗留固定临时目录（若有），避免系统中存在重复 Bundle ID 副本
rm -rf /tmp/mic-build

echo "已编译、临时签名并安装: $INSTALL_APP"
