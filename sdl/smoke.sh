#!/bin/sh
# Play the built-in game on an invisible screen. Usage: sh sdl/smoke.sh OUTDIR
# Needs Xvfb, xdotool and ImageMagick. The paddle stays still until a key
# reaches the game, so a changed picture shows that window and input work.
set -eu
out=$1
mkdir -p "$out"
# A new, empty home, so that no real games or settings are used.
HOME=$(mktemp -d)
export HOME
unset XDG_DATA_HOME XDG_CONFIG_HOME
export DISPLAY=:97 SDL_VIDEO_DRIVER=x11 SDL_AUDIO_DRIVER=dummy
Xvfb $DISPLAY -screen 0 1280x800x24 >"$out/xvfb.txt" 2>&1 &
screen=$!
game=
trap 'kill $game $screen 2>/dev/null || true' EXIT
fail() { echo "FAILED: $1"; cat "$out/player.txt"; exit 1; }
sleep 2
./target/ectoplasm --play >"$out/player.txt" 2>&1 &
game=$!
sleep 3
kill -0 $game 2>/dev/null || fail "the player stopped early"
window=$(xdotool search --onlyvisible --pid $game | head -1)
[ -n "$window" ] || window=$(xdotool search --onlyvisible --class ectoplasm | head -1)
[ -n "$window" ] || fail "no window appeared"
echo "window: $(xdotool getwindowname "$window")"
xdotool windowfocus --sync "$window"
sleep 1
shot() { import -window root "$out/$1.png"; }
same() { [ "$(compare -metric AE "$out/$1.png" "$out/$2.png" null: 2>&1 | cut -d' ' -f1)" = 0 ]; }
shot before
sleep 1
shot still
same before still || fail "the picture moved without input"
colors=$(identify -format %k "$out/before.png")
[ "$colors" -ge 3 ] || fail "the picture is blank"
xdotool keydown d
sleep 1
xdotool keyup d
shot moved
same still moved && fail "the paddle ignored a key"
# The bar comes up with the pointer. Its first button stops the ball.
xdotool mousemove --window "$window" 18 625
sleep 1
shot bar
same moved bar && fail "the bar did not appear"
xdotool click 1
sleep 1
echo "window: $(xdotool getwindowname "$window")"
shot paused
same bar paused && fail "the pause button did nothing"
xdotool keydown a
sleep 1
xdotool keyup a
shot frozen
same paused frozen || fail "the paddle moved while paused"
xdotool key Escape
sleep 2
kill -0 $game 2>/dev/null && fail "Escape did not quit"
wait $game || fail "the player ended with an error"
# The next start goes on with the last game where it was closed.
games="$HOME/.local/share/ectoplasm/games"
mkdir -p "$games"
./target/ectoplasm --paddle-rom > "$games/paddle.gba"
again() {
    ./target/ectoplasm --play >"$out/player.txt" 2>&1 &
    game=$!
    window=$(xdotool search --sync --onlyvisible --class ectoplasm | head -1)
    xdotool windowfocus --sync "$window"
}
leave() {
    xdotool key Escape
    wait $game || fail "the player ended with an error"
}
xdotool mousemove 2 2 # Away from the window, so that the bar stays hidden.
printf paddle.gba > "$games/.last"
again
sleep 2
xdotool keydown d
sleep 1
xdotool keyup d
shot left
leave
[ "$(cat "$games/.last")" = paddle.gba ] || fail "the last game was not noted"
again
sleep 1
name=$(xdotool getwindowname "$window")
echo "window: $name"
case "$name" in *"Continued where you left off"*) ;; *) fail "the game did not continue" ;; esac
shot continued
same left continued || fail "the game continued somewhere else"
leave
echo "window, picture, input, bar, quit and continuing work"
