#!/bin/zsh
# Builds Macyomi.app, signs it ad hoc, and (with --install) copies it to /Applications.
#
#   Scripts/package.sh            → build/Macyomi.app
#   Scripts/package.sh --install  → also replaces /Applications/Macyomi.app and opens it
set -euo pipefail

ROOT="${0:A:h:h}"
APP="$ROOT/build/Macyomi.app"
VERSION="0.7.3"

cd "$ROOT"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/Macyomi"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Macyomi"
cp "$ROOT/Resources/compose.yaml" "$APP/Contents/Resources/compose.yaml"
cp "$ROOT/Resources/compose.tunnel.yaml" "$APP/Contents/Resources/compose.tunnel.yaml"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Macyomi</string>
    <key>CFBundleDisplayName</key><string>Macyomi</string>
    <key>CFBundleIdentifier</key><string>local.macyomi</string>
    <key>CFBundleExecutable</key><string>Macyomi</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - --timestamp=none "$APP"
codesign --verify "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x Macyomi 2>/dev/null && sleep 1 || true
    rm -rf /Applications/Macyomi.app
    cp -R "$APP" /Applications/Macyomi.app
    open /Applications/Macyomi.app
    echo "Installed /Applications/Macyomi.app"
fi
