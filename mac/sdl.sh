#!/bin/sh
# Put a pinned copy of SDL3 for Apple silicon in target/sdl3, once.
set -e
cd "$(dirname "$0")/.."
version=3.4.22
sum=9f5e89a9280b25ed82fc74f647d56fc75e5aac10da3e79851db43c9725365231
out=target/sdl3
[ "$(cat $out/version 2>/dev/null)" = "$version $PWD" ] && exit 0

work=$(mktemp -d)
trap 'hdiutil detach -quiet "$work/disk" 2>/dev/null || true; rm -rf "$work"' EXIT
echo "Downloading SDL $version"
curl -fsSL --retry 3 -o "$work/sdl.dmg" \
    "https://github.com/libsdl-org/SDL/releases/download/release-$version/SDL3-$version.dmg"
echo "$sum  $work/sdl.dmg" | shasum -a 256 -c - >/dev/null
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/disk" "$work/sdl.dmg"
framework="$work/disk/SDL3.xcframework/macos-arm64_x86_64/SDL3.framework"
rm -rf $out
mkdir -p $out/include $out/lib
cp -R "$framework/Versions/A/Headers" $out/include/SDL3
lipo "$framework/Versions/A/SDL3" -thin arm64 -output $out/lib/libSDL3.dylib
# Programs built here find it at its full path. mac/bundle.sh changes that.
install_name_tool -id "$PWD/$out/lib/libSDL3.dylib" $out/lib/libSDL3.dylib 2>/dev/null
codesign --force --sign - $out/lib/libSDL3.dylib 2>/dev/null
cp "$work/disk/License.txt" $out/LICENSE.txt 2>/dev/null || cp "$work/disk/LICENSE.txt" $out/LICENSE.txt
echo "$version $PWD" > $out/version
