#!/bin/sh
# Build a device app for the player's signing tool.
set -eu
xcodebuild build -quiet -project ios/Ectoplasm.xcodeproj -scheme Ectoplasm -configuration Release \
    -destination generic/platform=iOS -derivedDataPath target/ios CODE_SIGNING_ALLOWED=NO IPHONEOS_DEPLOYMENT_TARGET=17.4
app=target/ios/Build/Products/Release-iphoneos/Ectoplasm.app
lipo -verify_arch arm64 "$app/Ectoplasm"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/Payload/Ectoplasm.app"
if [ -n "${ECTOPLASM_VERSION:-}" ]; then
    for key in CFBundleShortVersionString CFBundleVersion; do
        plutil -replace "$key" -string "$ECTOPLASM_VERSION" "$stage/Payload/Ectoplasm.app/Info.plist"
    done
fi
ditto -ck --keepParent "$stage/Payload" target/Ectoplasm.ipa
unzip -tq target/Ectoplasm.ipa
unzip -Z1 target/Ectoplasm.ipa | grep -x 'Payload/Ectoplasm.app/Ectoplasm'
