#!/bin/sh
# Play in the iPhone simulator. Usage: sh ios/smoke.sh OUTDIR
# Needs target/ectoplasm, to export the cartridge that the test plays.
set -eu
out=$1
mkdir -p "$out"
rm -rf "$out/results.xcresult"
project=ios/Ectoplasm.xcodeproj
phone=$(xcrun simctl list devices available | grep -E '^ +iPhone' | head -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl list devices available | grep "$phone"
xcrun simctl boot "$phone" 2>/dev/null || true
xcodebuild build-for-testing -quiet -project $project -scheme Ectoplasm \
    -destination "id=$phone" -derivedDataPath target/ios CODE_SIGNING_ALLOWED=NO
xcrun simctl bootstatus "$phone" -b >/dev/null
app=target/ios/Build/Products/Debug-iphonesimulator/Ectoplasm.app
name=io.github.jklafka.ectoplasm.ios
xcrun simctl install "$phone" "$app"
folder=$(xcrun simctl get_app_container "$phone" $name data)/Documents
mkdir -p "$folder"
./target/ectoplasm --paddle-rom > "$folder/paddle.gba"
status=0
xcodebuild test-without-building -project $project -scheme Ectoplasm -destination "id=$phone" \
    -derivedDataPath target/ios -parallel-testing-enabled NO -resultBundlePath "$out/results.xcresult" || status=$?
xcrun xcresulttool export attachments --path "$out/results.xcresult" --output-path "$out/pictures" || true
exit $status
