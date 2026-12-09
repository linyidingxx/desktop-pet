#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

APP=dist/DesktopPet.app

echo "==> swift build (release)"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/DesktopPet"

echo "==> assemble $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/DesktopPet"
if [ -d Assets ]; then
  cp -R Assets "$APP/Contents/Resources/Assets"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>DesktopPet</string>
  <key>CFBundleDisplayName</key><string>桌面宠物</string>
  <key>CFBundleIdentifier</key><string>com.bayashi.desktop-pet</string>
  <key>CFBundleExecutable</key><string>DesktopPet</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>LSMultipleInstancesProhibited</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

plutil -lint "$APP/Contents/Info.plist" >/dev/null
echo "==> ad-hoc codesign"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "built: $APP"
echo "run:   open -n $APP"
