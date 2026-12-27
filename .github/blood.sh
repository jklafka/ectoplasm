#!/bin/sh
# Move the repository to another Blood release: sh .github/blood.sh 0.0.23
set -e
cd "$(dirname "$0")/.."
version=$1
echo "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' || { echo "usage: sh .github/blood.sh X.Y.Z" >&2; exit 2; }
sums=$(curl -fsSL --retry 3 "https://github.com/anomalyco/blood/releases/download/v$version/SHA256SUMS.txt")
new=$(for system in linux-x86_64 macos-arm64 windows-x86_64; do
    ext=tar.gz
    if [ "$system" = windows-x86_64 ]; then ext=zip; fi
    echo "$sums" | grep -Ex "[0-9a-f]{64}  blood-$version-$system\.$ext" || { echo "No $system build of $version" >&2; exit 1; }
done)
echo "$new" > .github/blood.sha256
sed "s/^\( *toolchain: \)\".*\"$/\1\"$version\"/" package.blood > package.blood.new
mv package.blood.new package.blood
grep -q "toolchain: \"$version\"" package.blood
