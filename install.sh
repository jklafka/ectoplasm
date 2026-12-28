#!/bin/sh
# Install the newest Ectoplasm release on a Mac and open it.
set -e

[ "$(uname)" = Darwin ] || { echo "This installs the Mac app. For other systems see https://github.com/jklafka/ectoplasm/blob/main/installation.md" >&2; exit 1; }
[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || { echo "The released app needs a Mac with Apple silicon." >&2; exit 1; }

folder=${ECTOPLASM_FOLDER:-/Applications}
[ -w "$folder" ] || folder="$HOME/Applications"
mkdir -p "$folder"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
echo "Downloading Ectoplasm"
curl -fsSL --retry 3 -o "$work/Ectoplasm.zip" \
    "${ECTOPLASM_URL:-https://github.com/jklafka/ectoplasm/releases/latest/download/Ectoplasm.zip}"
ditto -xk "$work/Ectoplasm.zip" "$work/new"
codesign --verify --strict "$work/new/Ectoplasm.app"

# Replace the old copy only once the new one is complete. An open app needs its
# old copy until it quits, as macOS shows no file dialogs for an app without
# files. -a includes the app that started this script.
open=$(pgrep -af "^$folder/Ectoplasm.app/Contents/MacOS/" || true)
[ ! -e "$folder/Ectoplasm.app" ] || mv "$folder/Ectoplasm.app" "$work/old.app"
if ! mv "$work/new/Ectoplasm.app" "$folder/Ectoplasm.app"; then
    [ ! -e "$work/old.app" ] || mv "$work/old.app" "$folder/Ectoplasm.app"
    exit 1
fi
echo "Installed $folder/Ectoplasm.app"
if [ -n "$open" ]; then
    trap - EXIT
    (
        trap '' HUP
        for app in $open; do
            while kill -0 "$app" 2>/dev/null; do sleep 5; done
        done
        rm -rf "$work"
    ) < /dev/null > /dev/null 2>&1 &
fi
[ -n "$ECTOPLASM_QUIET" ] || open "$folder/Ectoplasm.app"
