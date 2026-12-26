#!/bin/sh
# Build target/Ectoplasm.app, signed for this Mac only.
set -e
cd "$(dirname "$0")/.."
app=target/Ectoplasm.app
sh mac/sdl.sh
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks"
blood build ectoplasm.main --lto=full -o "$app/Contents/MacOS/ectoplasm"
cp target/sdl3/lib/libSDL3.dylib "$app/Contents/Frameworks/"
install_name_tool -change "$PWD/target/sdl3/lib/libSDL3.dylib" @executable_path/../Frameworks/libSDL3.dylib \
    "$app/Contents/MacOS/ectoplasm" 2>/dev/null
cp mac/Info.plist "$app/Contents/Info.plist"
codesign --force --deep --sign - "$app"
echo "Built $app"
