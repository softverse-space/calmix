#!/bin/zsh
# Builds the spike as a minimal .app bundle, so macOS asks for the
# "System Audio Recording" permission for this app and not for the terminal.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/CalmixSpike1.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/TapPassthrough "$APP/Contents/MacOS/CalmixSpike1"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>sk.softverse.Calmix.spike1</string>
  <key>CFBundleName</key><string>CalmixSpike1</string>
  <key>CFBundleExecutable</key><string>CalmixSpike1</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAudioCaptureUsageDescription</key><string>Calmix Spike 1 captures system audio to test the equalizer pipeline.</string>
</dict>
</plist>
PLIST
codesign --force --sign - --options runtime "$APP"
echo "Built $APP"
