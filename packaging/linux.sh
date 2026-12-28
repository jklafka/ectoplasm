#!/bin/sh
# Package the tested player and let apt supply the SDL runtime.
set -eu
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
install -Dm755 target/ectoplasm "$root/usr/lib/ectoplasm/ectoplasm"
install -Dm644 assets/valley.bmp "$root/usr/lib/ectoplasm/valley.bmp"
install -Dm644 assets/home.wav "$root/usr/lib/ectoplasm/home.wav"
[ -z "${ECTOPLASM_VERSION:-}" ] || echo "$ECTOPLASM_VERSION" > "$root/usr/lib/ectoplasm/version.txt"
install -Dm644 LICENSE "$root/usr/share/doc/ectoplasm/copyright"
mkdir -p "$root/usr/bin" "$root/usr/share/applications" "$root/DEBIAN"
ln -s ../lib/ectoplasm/ectoplasm "$root/usr/bin/ectoplasm"
cat > "$root/usr/share/applications/ectoplasm.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Ectoplasm
Exec=/usr/bin/ectoplasm --play
Terminal=false
Categories=Game;Emulator;
DESKTOP
cat > "$root/DEBIAN/control" <<CONTROL
Package: ectoplasm
Version: ${ECTOPLASM_VERSION:-0.0.0}
Architecture: amd64
Maintainer: Ectoplasm <jklafka@users.noreply.github.com>
Depends: libc6 (>= 2.41), libsdl3-0 (>= 3.2)
Recommends: xdg-desktop-portal | zenity, avahi-daemon, libavahi-compat-libdnssd1
Description: Game Boy, Game Boy Advance, NES and Super Nintendo emulator
CONTROL
ldd target/ectoplasm | grep -q libSDL3
deb=target/ectoplasm-linux-amd64.deb
dpkg-deb --root-owner-group --build "$root" "$deb"
dpkg -i "$deb"
(cd /tmp && /usr/bin/ectoplasm) | cmp - target/frame.ppm
