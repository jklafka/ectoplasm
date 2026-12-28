#!/bin/sh
# The app tells when a newer version downloads, when it is in place, and nothing
# after a download that failed. A stand-in for update.sh plays both.
set -e
cd "$(dirname "$0")/.."
work=$(mktemp -d)
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
app="$work/Applications/Ectoplasm.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/Library/Logs"
cat > "$work/test.m" <<'C'
#import <AppKit/AppKit.h>
#include "update.h"
int main(void) {
    @autoreleasepool {
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 480, 100)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
        update_start();
        UpdateState last = updateNone;
        for (int i = 0; i < 60; ++i) {
            const char *version;
            UpdateState now = update_state(&version);
            update_show((__bridge void *)window);
            if (now != last) printf("%s\n", now ? window.subtitle.UTF8String : "nothing");
            last = now;
            [NSThread sleepForTimeInterval:0.05];
        }
    }
}
C
clang -fobjc-arc -Imac "$work/test.m" mac/update.m -framework AppKit -o "$app/Contents/MacOS/ectoplasm"
try() { # What the script does after "Updating", and what the app must say.
    cp mac/Info.plist "$app/Contents/"
    printf 'echo "Updating $2 to 9.0.1"\nsleep 1\n%s\n' "$1" > "$app/Contents/Resources/update.sh"
    said=$(CFFIXED_USER_HOME="$work" HOME="$work" "$app/Contents/MacOS/ectoplasm")
    [ "$said" = "$2" ] || { echo "The app said: $said"; exit 1; }
}
try 'plutil -replace CFBundleShortVersionString -string 9.0.1 "$1/Contents/Info.plist"' "Downloading v9.0.1
v9.0.1 opens next time"
try 'exit 1' "Downloading v9.0.1
nothing"
echo "The app tells about its updates"
