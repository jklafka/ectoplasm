#!/bin/sh
# The installed app runs this when it starts and every few hours: update.sh APP VERSION
# A newer release takes the app's place.
set -e
# Two open copies of the app must not install at once.
[ -n "$ECTOPLASM_LOCKED" ] || {
    mkdir -p "$HOME/Library/Caches"
    ECTOPLASM_LOCKED=1 exec /usr/bin/lockf -k -s -t 0 "$HOME/Library/Caches/io.github.jklafka.ectoplasm.lock" sh "$0" "$@"
}
app=$1 have=$2
site=${ECTOPLASM_RELEASES:-https://github.com/jklafka/ectoplasm/releases}
[ -w "$app" ] && [ -w "$(dirname "$app")" ] || { echo "$app cannot be replaced by this user"; exit 0; }
# The page of the newest release is a redirect to its tag.
page=$(curl -fsS --max-time 30 -o /dev/null -w '%{redirect_url}' "$site/latest")
new=${page##*/v}
echo "$new" | grep -Eqx '[0-9]+(\.[0-9]+)+' || { echo "No release at $page"; exit 1; }
if [ "$new" = "$have" ] || [ "$(printf '%s\n' "$have" "$new" | sort -V | tail -1)" = "$have" ]; then
    echo "$have is the newest"
    exit 0
fi
echo "Updating $have to $new"
ECTOPLASM_URL="$site/download/v$new/Ectoplasm.zip" ECTOPLASM_FOLDER=$(dirname "$app") ECTOPLASM_QUIET=1 \
    sh "$(dirname "$0")/install.sh"
