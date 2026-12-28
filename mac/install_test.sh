#!/bin/sh
# An app that updates itself must still have its files, or macOS shows it no
# file dialogs. Its old copy goes once it has quit.
set -e
cd "$(dirname "$0")/.."
work=$(mktemp -d)
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/temporary" "$work/folder" "$work/Ectoplasm.app/Contents/MacOS"
cp mac/Info.plist "$work/Ectoplasm.app/Contents/"
cat > "$work/app.c" <<'C'
#include <libproc.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
int main(void) {
    char path[PROC_PIDPATHINFO_MAXSIZE];
    if (system("sh ./install.sh")) return 1; // As the updater does, from inside the app.
    if (proc_pidpath(getpid(), path, sizeof path) <= 0) { puts("The open app has lost its files"); return 1; }
    return 0;
}
C
clang "$work/app.c" -o "$work/Ectoplasm.app/Contents/MacOS/ectoplasm"
codesign --force --sign - "$work/Ectoplasm.app"
ditto -ck --keepParent "$work/Ectoplasm.app" "$work/Ectoplasm.zip"
mv "$work/Ectoplasm.app" "$work/folder/"
TMPDIR="$work/temporary" ECTOPLASM_URL="file://$work/Ectoplasm.zip" ECTOPLASM_FOLDER="$work/folder" ECTOPLASM_QUIET=1 \
    "$work/folder/Ectoplasm.app/Contents/MacOS/ectoplasm"
codesign --verify --strict "$work/folder/Ectoplasm.app"
n=0
while [ -n "$(ls "$work/temporary")" ]; do
    n=$((n + 1))
    [ $n -lt 20 ] || { echo "The old copy was left behind"; exit 1; }
    sleep 1
done
echo "The open app kept its files, and they went when it quit"
