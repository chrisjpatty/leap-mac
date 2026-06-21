#!/bin/bash
# Package the LeapMacApp executable into a proper LeapMac.app bundle:
# menu-bar-only (LSUIElement), stable bundle id so the System Events permission
# sticks, ad-hoc signed. Usage: scripts/make-app.sh [debug|release]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"

cd "$ROOT"
swift build -c "$CONFIG" --product LeapMacApp
BIN="$(swift build -c "$CONFIG" --product LeapMacApp --show-bin-path)/LeapMacApp"

APP="$ROOT/build/LeapMac.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/LeapMac"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>LeapMac</string>
    <key>CFBundleDisplayName</key>     <string>LeapMac</string>
    <key>CFBundleIdentifier</key>      <string>com.leapmac.LeapMac</string>
    <key>CFBundleExecutable</key>      <string>LeapMac</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleShortVersionString</key> <string>0.1.0</string>
    <key>CFBundleVersion</key>         <string>1</string>
    <key>LSMinimumSystemVersion</key>  <string>14.0</string>
    <key>NSHighResolutionCapable</key> <true/>
    <key>LSUIElement</key>             <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>LeapMac sends keystrokes via System Events to run your gesture shortcuts.</string>
</dict>
</plist>
PLIST

# Ad-hoc sign so the bundle has a stable identity for TCC (Automation) grants.
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "warning: codesign failed (continuing)"

echo "Built $APP"
echo "Launch with:  open \"$APP\""
