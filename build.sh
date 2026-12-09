#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p build
staging="$(mktemp -d "${TMPDIR:-/tmp}/colorpanels.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
bundle="$staging/Colorpanels.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp Resources/Colorpanels.icns "$bundle/Contents/Resources/Colorpanels.icns"

cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.colorpanel.prototype</string>
<key>CFBundleName</key><string>Colorpanels</string>
<key>CFBundleExecutable</key><string>Colorpanels</string>
<key>CFBundleIconFile</key><string>Colorpanels.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>23</string>
<key>CFBundleShortVersionString</key><string>0.23</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

xcrun swiftc -O -warnings-as-errors -module-cache-path "$PWD/build/ModuleCache" \
    -target "$(uname -m)-apple-macosx26.0" Sources/*.swift -o "$bundle/Contents/MacOS/Colorpanels"
xattr -cr "$bundle"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
ditto -c -k --keepParent "$bundle" "$staging/Colorpanels-Prototype.zip"
rm -rf build/Colorpanels.app
ditto --noextattr "$bundle" build/Colorpanels.app
mv "$staging/Colorpanels-Prototype.zip" build/Colorpanels-Prototype.zip
