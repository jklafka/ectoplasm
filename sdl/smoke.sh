#!/bin/sh
# Play the built-in game on an invisible screen. Usage: sh sdl/smoke.sh OUTDIR
# Needs Xvfb, xdotool and ImageMagick. The paddle stays still until a key
# reaches the game, so a changed picture shows that window and input work.
set -eu
out=$1
mkdir -p "$out"
clang native/controller_test.c -o target/controller-test
target/controller-test
clang native/valley_test.c -lSDL3 -lm -o target/valley-test
target/valley-test
# A new, empty home, so that no real games or settings are used.
HOME=$(mktemp -d)
export HOME
unset XDG_DATA_HOME XDG_CONFIG_HOME
clang sdl/library_test.c native/bar.c native/device.c -lSDL3 -lm -o target/library-test
mkdir "$HOME/picker"
touch "$HOME/picker/a.gba" "$HOME/picker/z.gba"
SDL_VIDEO_DRIVER=dummy SDL_AUDIO_DRIVER=dummy timeout 15 target/library-test "$HOME/picker"
export DISPLAY=:97 SDL_VIDEO_DRIVER=x11 SDL_AUDIO_DRIVER=dummy
Xvfb $DISPLAY -screen 0 1280x800x24 >"$out/xvfb.txt" 2>&1 &
screen=$!
game=
trap 'kill $game $screen 2>/dev/null || true' EXIT
fail() { echo "FAILED: $1"; cat "$out/player.txt"; exit 1; }
sleep 2
games="$HOME/.local/share/ectoplasm/games"
mkdir -p "$games"
"${PLAYER:-./target/ectoplasm}" --paddle-rom > "$games/paddle.gba"
"${PLAYER:-./target/ectoplasm}" --play >"$out/player.txt" 2>&1 &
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
shot library
xdotool key --delay 150 Down Return Down Return Return # Library, Game Boy Advance, then the demo cartridge.
sleep 2
window=$(xdotool search --onlyvisible --class ectoplasm | head -1)
xdotool windowfocus --sync "$window"
sleep 2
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
# Escape goes Home, where it does nothing more. Quitting is Control-Q.
leave() {
    for _ in 1 2; do
        xdotool key Escape
        sleep 2
        kill -0 $game 2>/dev/null || fail "Escape quit"
        window=$(xdotool search --onlyvisible --class ectoplasm | head -1)
        xdotool windowfocus --sync "$window"
        name=$(xdotool getwindowname "$window")
        [ "$name" = "Ectoplasm Library" ] || fail "Escape did not go Home but to $name"
    done
    xdotool key ctrl+q
    wait $game || fail "the player ended with an error"
}
leave
# Pick the cartridge by system, then continue it from Recently Played.
again() {
    "${PLAYER:-./target/ectoplasm}" --play >"$out/player.txt" 2>&1 &
    game=$!
    window=$(xdotool search --sync --onlyvisible --class ectoplasm | head -1)
    xdotool windowfocus --sync "$window"
    xdotool key --delay 150 "$@"
    sleep 1
    window=$(xdotool search --onlyvisible --class ectoplasm | head -1)
    xdotool windowfocus --sync "$window"
}
again Down Return Down Return Return Down Return # Power on after the earlier automatic save.
sleep 2
xdotool keydown d
sleep 1
xdotool keyup d
shot left
leave
[ -s "$games/paddle.gba.blood.state0" ] || fail "missing automatic save"
again Return Return Return
name=$(xdotool getwindowname "$window")
echo "window: $name"
case "$name" in *"Continued where you left off"*) ;; *) fail "the game did not continue" ;; esac
sleep 3 # The bar shows for a moment in a new window.
shot continued
same left continued || fail "the game continued somewhere else"
leave
# Behind another window the game waits, unless a setting lets it go on.
behind() { # Serve, let nothing have the keyboard, and take two pictures.
    again Return Return Return
    sleep 3
    xdotool key j
    sleep 0.3
    xdotool windowfocus 1
    sleep 0.5
    shot "$1-early"
    sleep 0.5
    shot "$1-late"
    xdotool windowfocus --sync "$window"
    leave
}
behind waits
same waits-early waits-late || fail "the game went on behind another window"
settings="$HOME/.local/share/Ectoplasm/player.conf"
printf 'volume 1\ntelevision 1\nmusic 1\nperformance 0\nbackground 1\n' > "$settings"
behind goes
same goes-early goes-late && fail "the game did not go on behind another window"

# Two players pair by typing a code, and the second takes over the first's game.
# This needs avahi-daemon, which finds devices on the network.
if ! avahi-daemon --check 2>/dev/null; then
    echo "window, picture, input, bar, quit and continuing work. No avahi-daemon, so pairing was not tried"
    exit 0
fi
first=$HOME
second=$(mktemp -d)
twin=
trap 'kill $game $twin $screen 2>/dev/null || true' EXIT
start() { # Start a player with this home and set $process and $window.
    before=$(xdotool search --onlyvisible --class ectoplasm 2>/dev/null || true)
    HOME=$1 "${PLAYER:-./target/ectoplasm}" --play "$2" >>"$out/player.txt" 2>&1 &
    process=$!
    window=
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        sleep 0.5
        for each in $(xdotool search --onlyvisible --class ectoplasm 2>/dev/null || true); do
            case " $(echo $before) " in *" $each "*) ;; *) window=$each ;; esac
        done
        [ -z "$window" ] || return 0
    done
    fail "no window appeared"
}
start "$first" "$games/paddle.gba"
game=$process
one=$window
start "$second" ""
twin=$process
two=$window
sleep 1
xdotool windowfocus --sync "$one"
xdotool key ctrl+p
sleep 1
code=$(xdotool getwindowname "$one" | sed -n 's/^This device: \([A-Z0-9-]*\) .*/\1/p')
[ -n "$code" ] || fail "no code was shown"
xdotool windowfocus --sync "$two"
xdotool key ctrl+p
sleep 1
xdotool type --delay 60 "$(echo "$code" | tr A-Z a-z)"
xdotool key Return
games="$second/.local/share/ectoplasm/games"
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    sleep 1
    [ -z "$(ls "$games/.incoming" 2>/dev/null)" ] || break
done
grep -q '^peer ' "$games/.devices" || fail "the players did not pair"
[ -n "$(ls "$games/.incoming")" ] || fail "the game did not arrive"
sleep 2
shot asked
# This screen has no window manager to give the question the keyboard.
question=$(xdotool search --onlyvisible --name '^Another device$' | head -1)
[ -n "$question" ] || fail "nothing was asked"
xdotool windowfocus --sync "$question"
xdotool key Return # Continue.
# The game opens in a new window.
taken=
for _ in 1 2 3 4 5 6 7 8 9 10; do
    sleep 0.5
    taken=$(xdotool search --onlyvisible --name 'Continued where you left off' 2>/dev/null | head -1 || true)
    [ -z "$taken" ] || break
done
shot taken
[ -n "$taken" ] || fail "the second player did not continue the game"
cmp "$games/paddle.gba" "$first/.local/share/ectoplasm/games/paddle.gba" || fail "the game was not taken over"
kill $twin $game
wait $twin $game || fail "a player ended with an error"
echo "window, picture, input, bar, quit, continuing and pairing work"
