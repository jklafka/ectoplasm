#!/bin/sh
# Print the next release's number after the newest one: sh mac/version.sh 0.1.1
# That is one more in the last place, or mac/Info.plist's own if it is higher.
set -e
ours=$(sed -n 's/.*CFBundleShortVersionString<\/key><string>\(.*\)<\/string>.*/\1/p' "$(dirname "$0")/Info.plist")
next=$(echo "$1" | awk -F. '{ print $1 "." $2 "." $3 + 1 }')
printf '%s\n' "$ours" "$next" | sort -V | tail -1
