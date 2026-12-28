#!/bin/sh
# Build target/Ectoplasm.app, signed for this Mac only.
set -e
cd "$(dirname "$0")/.."
app=target/Ectoplasm.app
sh mac/sdl.sh
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
rm -f "$app/Contents/Resources/version.txt"
blood build ectoplasm.main --lto=full -o "$app/Contents/MacOS/ectoplasm"
cp target/sdl3/lib/libSDL3.dylib "$app/Contents/Frameworks/"
install_name_tool -change "$PWD/target/sdl3/lib/libSDL3.dylib" @executable_path/../Frameworks/libSDL3.dylib \
    "$app/Contents/MacOS/ectoplasm" 2>/dev/null
cp mac/Info.plist "$app/Contents/Info.plist"
if [ -n "$ECTOPLASM_VERSION" ]; then
    plutil -replace CFBundleShortVersionString -string "$ECTOPLASM_VERSION" "$app/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "$ECTOPLASM_VERSION" "$app/Contents/Info.plist"
    echo "$ECTOPLASM_VERSION" > "$app/Contents/Resources/version.txt"
fi
cp assets/valley.bmp assets/home.wav install.sh mac/update.sh mac/Ectoplasm.icns "$app/Contents/Resources/"
codesign --force --deep --sign - "$app"
echo "Built $app"
