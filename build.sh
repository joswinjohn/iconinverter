#!/bin/bash
# Builds build/IconInverter.app for Apple silicon and Intel. Set SIGN_IDENTITY to sign with a certificate instead of ad hoc.
set -euo pipefail
cd "$(dirname "$0")"
# One build per architecture, joined with lipo: a single multi-arch build would need full Xcode.
BINARIES=()
for arch in arm64 x86_64; do
  args=(-c release --product IconInverter --triple "$arch-apple-macosx13.0")
  swift build "${args[@]}"
  BINARIES+=("$(swift build "${args[@]}" --show-bin-path)/IconInverter")
done
APP=build/IconInverter.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/IconInverter"
if [ ! -f build/AppIcon.icns ] || [ scripts/make-icon.swift -nt build/AppIcon.icns ]; then
  swift scripts/make-icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>IconInverter</string>
<key>CFBundleIdentifier</key><string>local.iconinverter</string>
<key>CFBundleName</key><string>IconInverter</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $PWD/$APP"
