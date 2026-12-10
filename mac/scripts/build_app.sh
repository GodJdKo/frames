#!/bin/bash
# Builds Frames.app into ./build
set -euo pipefail
cd "$(dirname "$0")/.."
# ARCHS is empty for a quick build for this Mac; the GitHub build passes both processor types.
# VERSION is the number the app reports and compares when it looks for updates; a release build sets it from the tag.
VERSION="${VERSION:-1.0.1}"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || { echo "VERSION must look like 1.2.3, not '$VERSION'" >&2; exit 1; }
swift build -c release ${ARCHS:-}
APP=build/Frames.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp "$(swift build -c release ${ARCHS:-} --show-bin-path)/Frames" "$APP/Contents/MacOS/Frames"
bash scripts/strings.sh "$APP/Contents/Resources"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Frames</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>fr</string><string>es</string><string>de</string><string>it</string></array>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>local.frames.app</string>
  <key>CFBundleExecutable</key><string>Frames</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>__VERSION__</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.graphics-design</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocalNetworkUsageDescription</key><string>Frames finds your other devices on this network to keep your library in sync.</string>
  <key>NSBluetoothAlwaysUsageDescription</key><string>Frames finds your other devices nearby to keep your library in sync, even without Wi-Fi.</string>
  <key>NSBonjourServices</key><array><string>_frames-sync._tcp</string></array>
  <key>UTExportedTypeDeclarations</key><array><dict>
    <key>UTTypeIdentifier</key><string>local.frames.project</string>
    <key>UTTypeDescription</key><string>Frames Project</string>
    <key>UTTypeConformsTo</key><array><string>public.data</string></array>
    <key>UTTypeTagSpecification</key><dict>
      <key>public.filename-extension</key><array><string>framesproject</string></array>
    </dict>
  </dict></array>
  <key>CFBundleDocumentTypes</key><array><dict>
    <key>CFBundleTypeName</key><string>Frames Project</string>
    <key>CFBundleTypeRole</key><string>Editor</string>
    <key>LSHandlerRank</key><string>Owner</string>
    <key>LSItemContentTypes</key><array><string>local.frames.project</string></array>
  </dict></array>
</dict></plist>
PLIST
sed -i '' "s/__VERSION__/$VERSION/" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"
