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

# Sign with a STABLE identity so TCC grants (Accessibility / Automation) persist
# across rebuilds — ad-hoc signatures change every build and reset the grants.
# Auto-detect a Developer ID or Apple Development identity; override with
# LEAPMAC_SIGN_ID; fall back to ad-hoc if none is available.
SIGN_ID="${LEAPMAC_SIGN_ID:-}"
if [ -z "$SIGN_ID" ]; then
    SIGN_ID="$(security find-identity -v -p codesigning | grep -m1 'Developer ID Application' | sed -E 's/.*"(.*)".*/\1/')"
fi
if [ -z "$SIGN_ID" ]; then
    SIGN_ID="$(security find-identity -v -p codesigning | grep -m1 'Apple Development' | sed -E 's/.*"(.*)".*/\1/')"
fi
if [ -n "$SIGN_ID" ]; then
    codesign --force --sign "$SIGN_ID" "$APP" && echo "signed: $SIGN_ID"
else
    echo "no stable identity found — ad-hoc signing (grants will NOT persist across rebuilds)"
    codesign --force --sign - "$APP"
fi

# Refresh LaunchServices registration so a freshly re-signed bundle launches
# cleanly (avoids the occasional `open` error -600 on rapid rebuild/relaunch).
"/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister" -f "$APP" 2>/dev/null || true

echo "Built $APP"
echo "Launch with:  open \"$APP\""
