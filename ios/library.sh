#!/bin/sh
# Xcode runs this to compile the emulator before it links the app.
set -eu
cd "$(dirname "$0")/.."
case "$PLATFORM_NAME" in
    iphoneos) target=ios-arm64 ;;
    iphonesimulator) target=ios-sim-arm64 ;;
    *) echo "error: no emulator library for $PLATFORM_NAME"; exit 1 ;;
esac
# Xcode started from the Dock does not have the shell's PATH, so ask the shell.
blood=$(command -v blood || "${SHELL:-/bin/zsh}" -lic 'command -v blood' 2>/dev/null | tail -1)
if [ ! -x "$blood" ]; then
    echo "error: Blood was not found. Install the version that package.blood names and add its folder to PATH in ~/.zprofile."
    exit 1
fi
mkdir -p "$DERIVED_FILE_DIR"
# Xcode's own settings, such as SDKROOT, would mislead the compiler.
run() { env -i HOME="$HOME" PATH="$PATH" TMPDIR="${TMPDIR:-/tmp}" DEVELOPER_DIR="$DEVELOPER_DIR" "$blood" "$@"; }
run load .
run build ectoplasm --emit staticlib --target "$target" -o "$DERIVED_FILE_DIR/libectoplasm.a"
