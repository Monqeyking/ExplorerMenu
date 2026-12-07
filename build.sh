#!/bin/zsh
# Builds ExplorerMenu.app with its Finder extension using swiftc only (no Xcode project needed).
# Set SIGN_IDENTITY to a code signing certificate name; without it the app is signed ad hoc.
set -euo pipefail
SRC=${0:A:h}
OUT=${OUT:-$SRC/build}
IDENTITY=${SIGN_IDENTITY:--}
APP=$OUT/ExplorerMenu.app
EXT=$APP/Contents/PlugIns/ExplorerMenuFinder.appex

rm -rf "$OUT" && mkdir -p "$APP/Contents/MacOS" "$EXT/Contents/MacOS"
TARGET="$(uname -m)-apple-macos14.0"

swiftc -O -target "$TARGET" -o "$APP/Contents/MacOS/ExplorerMenu" "$SRC/App/main.swift"
swiftc -O -target "$TARGET" -module-name ExplorerMenuFinder -parse-as-library \
  -Xlinker -e -Xlinker _NSExtensionMain -framework FinderSync \
  -o "$EXT/Contents/MacOS/ExplorerMenuFinder" "$SRC/FinderExtension/FinderSync.swift"

cp "$SRC/App/Info.plist" "$APP/Contents/Info.plist"
cp "$SRC/FinderExtension/Info.plist" "$EXT/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
python3 -I "$SRC/make_templates.py" "$APP/Contents/Resources"
# Both the app (file names) and the extension (menu texts) read the same translations.
mkdir -p "$EXT/Contents/Resources"
cp -R "$SRC"/Localization/*.lproj "$APP/Contents/Resources/"
cp -R "$SRC"/Localization/*.lproj "$EXT/Contents/Resources/"

codesign --force --options runtime --sign "$IDENTITY" \
  --entitlements "$SRC/FinderExtension/FinderExtension.entitlements" "$EXT"
codesign --force --options runtime --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP" && echo "BUILD OK: $APP"
