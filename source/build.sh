#!/bin/bash
# Builds "Focus Mode.app" from FocusMode.swift
set -e
cd "$(dirname "$0")"
APP="../Focus Mode.app"
TMP="$(mktemp -d)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# 1. Turn the Swift file into a program
for ARCH in arm64 x86_64; do swiftc -swift-version 5 -parse-as-library -O -target $ARCH-apple-macos14 \
  FocusMode.swift -o "$TMP/FocusMode-$ARCH"; done
lipo -create "$TMP/FocusMode-arm64" "$TMP/FocusMode-x86_64" -o "$APP/Contents/MacOS/FocusMode"

# 2. Make the icon
mkdir -p "$TMP/AppIcon.iconset"
swiftc -swift-version 5 MakeIcon.swift -o "$TMP/makeicon"
"$TMP/makeicon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

# 3. The app's name tag
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Focus Mode</string>
  <key>CFBundleDisplayName</key><string>Focus Mode</string>
  <key>CFBundleIdentifier</key><string>local.focusmode.app</string>
  <key>CFBundleExecutable</key><string>FocusMode</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

# 4. Sign it so the Mac is happy to open it
codesign --force --deep -s - "$APP"
rm -rf "$TMP"
echo "Built $APP"
