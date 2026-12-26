#!/bin/sh
# Build target/Ectoplasm.app, signed for this Mac only.
set -e
cd "$(dirname "$0")/.."
app=target/Ectoplasm.app
mkdir -p "$app/Contents/MacOS"
blood build ectoplasm.main --lto=full -o "$app/Contents/MacOS/ectoplasm"
cp mac/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "Built $app"
