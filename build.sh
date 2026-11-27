#!/bin/zsh
# Builds Singalong.app into ./build using swiftc directly (no Xcode required).
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Singalong.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Prefer the macOS 26 SDK: some Command Line Tools installs ship a newer SDK
# than their compiler supports. Fall back to the default SDK otherwise.
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
[ -d "$SDK" ] || SDK=$(xcrun --show-sdk-path)

swiftc -O -swift-version 5 -sdk "$SDK" -target "$(uname -m)-apple-macos13.0" \
  -framework AppKit -framework SwiftUI \
  Sources/Singalong/*.swift \
  -o "$APP/Contents/MacOS/Singalong"

# App icon: assets/AppIcon.png (1024px) -> AppIcon.icns
ICONSET=build/AppIcon.iconset
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s assets/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) assets/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"
