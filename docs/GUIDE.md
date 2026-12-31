# Guide

A Game Boy, Game Boy Advance, NES and Super Nintendo emulator for macOS, Windows, Linux and iPhone, with early support for the Nintendo 3DS, written in [Blood](https://github.com/anomalyco/blood).
Play the built-in paddle game or load an external `.gba`, `.nes` or `.sfc` file. No external ROMs or BIOS files are included.

The [cartridge](../src/paddle.blood) contains
original ARM instructions for input, movement, collisions and drawing. The
[Blood interpreter](../src/machine.blood) executes them. The window, input and
sound go through [SDL3](https://libsdl.org) in [one file](../sdl/player.c) on desktop systems.
[`ios/`](../ios/host.m) holds the iPhone app.

## Installation

[Download a packaged app](../installation.md) for your device. Only developers
building from source need Blood.

## Install on a Mac

This needs a Mac with Apple silicon and macOS 15 or later. It puts the newest release in your Applications
folder and opens it.

```sh
curl -fsSL https://raw.githubusercontent.com/jklafka/ectoplasm/main/install.sh | sh
```

The installed app looks for a newer release on GitHub when it starts and every four
hours while it stays open, and downloads and installs it in the background. If the new
version is in place while you are still at the top list of the library shown at startup,
the app says so and restarts into it after ten seconds, while its window is in front. Each key starts the ten
seconds again. Press Escape or click the notice to stay, and the new version opens the next time. Once you have opened a game
it never restarts by itself, and the new version runs the next time you open the app.
While it downloads, the library shows **Downloading** and the new version in the corner of its
picture, and during a game the window's title says so.
`~/Library/Logs/Ectoplasm update.log` tells what the last look did. To
stop this, run:

```sh
defaults write io.github.jklafka.ectoplasm AutoUpdate -bool false
```

Open a cartridge with Command-O, or from Finder with **Open With**. Once is
enough: the app copies it, and any saves next to it, to its own folder and lists it in the
**Games** menu. See [Your games](#your-games). The app is
not signed with an Apple developer certificate. If you download
`Ectoplasm.zip` from the [releases](https://github.com/jklafka/ectoplasm/releases)
in a browser instead, macOS blocks the first launch. Allow it under
**System Settings > Privacy & Security**.

## Build and play

From the repository root, with [Blood](https://github.com/anomalyco/blood/releases) and the macOS developer tools installed,
run the following commands. The first one downloads SDL3 into `target`, on a Mac only.
Blood asks to download the version that `package.blood` names if it is another one.

```sh
sh mac/sdl.sh
blood load .
blood test
blood check
blood lint
mkdir -p target
blood build ectoplasm.main -o target/ectoplasm
./target/ectoplasm --play
```

The app and `--play` open the library. Choose **Import cartridge** to add a game.
To try the paddle demo, use the `--paddle-rom` commands below, then press **J** or **Return** to serve. Move the paddle with **A** and **D**.
Keep the ball in play by catching it on the paddle. After a miss the ball
returns to the paddle. Press J to serve again. The game uses only these
controls. The emulator maps the full keypad for other cartridges.

| GBA button | Key |
|---|---|
| Up / Left / Down / Right | W / A / S / D |
| A / B | J / K |
| L / R | U / I |
| Start / Select | Return / Shift |

NES cartridges use the same keys without L and R. Super Nintendo cartridges
also use H for X and L for Y. These are the defaults. See [Controls](#controls) to change them or use a gamepad.

Move the pointer over the window to bring up a see-through bar at the bottom.
It pauses, saves and loads the current state slot, mutes, and sets the volume.
Click the house beside Load to save and exit to Home. You can also use **Games > Exit to Home**
on Mac or **Ctrl-Home** on Linux and Windows, including in 3DS games.
On a Mac the **Control** and **States** menus have the same commands.
It disappears two seconds after the pointer stops. The player remembers the volume.
Once a light gun is in use, only the bottom edge of the window brings it up.

**M** toggles sound, **P** pauses or resumes, **N** advances a single paused frame, **R** resets
and **Escape** saves and returns to Home. Switching to another app pauses the game and releases
all buttons. To let the game and its sound go on, turn on **Settings > Keep playing in background**, or
**Control > Keep Playing in Background** on a Mac. The keyboard then belongs to the other app.
Ectoplasm's own dialogs still pause the game. Resize the window for integer scaling, or press Control-Command-F for full screen.
**Command-O** imports another cartridge after saving the current game's state,
and the **Games** menu goes back to one you have opened before.
**View > Television Pixel Shape** shows NES and Super Nintendo games slightly
wider, as a television did. It is on at first.

To run the same game from a file, export the cartridge and supply its path.

```sh
./target/ectoplasm --paddle-rom > target/paddle.gba
./target/ectoplasm --play target/paddle.gba
```

This builds the same application as the releases, as `target/Ectoplasm.app`.

```sh
sh mac/bundle.sh
```

### Windows

The [portable ZIP](../installation.md#windows) opens the library when launched
without arguments. Use the Linux shortcuts below except Control-P. Windows
doesn't support device pairing or `--diff-mgba`. Games and controls are in
`%LOCALAPPDATA%\Ectoplasm\games` and `%LOCALAPPDATA%\Ectoplasm\controls.conf`.

### Linux

On Debian 13, install `clang`, `lld` and `libsdl3-dev`, then use the build
commands above. Without the SDL3 development files the build still makes replays, but
`--play` stops with a message.

There is no menu bar. These shortcuts take its place, and dropping a cartridge
file on the window imports it.

| Keys | Action |
|---|---|
| Control-O | Import a cartridge |
| Control-F | Full screen |
| Control-T | Television pixel shape |
| Control-1 / Control-2 | [Performance bar](#performance-bar) for the console / the computer |
| Control-P | [Pair with another device](#paired-devices) |
| Control-Q or Control-W | Quit |

The open dialog needs a desktop portal or `zenity`. It starts in the folder with your games.

### iPhone

For the [prebuilt IPA](../installation.md#iphone), use iOS 17.4 or later. To build from source, use a Mac with Apple
silicon, Xcode and Blood. The folder with `blood` must be on the PATH
that your shell sets, because Xcode asks it.

1. Connect the phone, and turn on **Settings > Privacy & Security > Developer Mode** on it.
2. Open `ios/Ectoplasm.xcodeproj`. Under **Signing & Capabilities** of the Ectoplasm
   target, choose your Apple ID as the team. If Xcode says that the bundle
   identifier is taken, change it to one of your own.
3. Choose the phone at the top of the window and press Run. The first time, the phone
   asks you to trust yourself under **Settings > General > VPN & Device Management**.

With a free Apple ID the app opens for seven days. Run it from Xcode again to
renew it. Your games and saves stay unless you delete the app.

**Games** lists your cartridges and imports more. They are in the Ectoplasm folder
in the Files app, next to their saves, so back up that folder. **Menu > Exit to Home** saves and returns to Games. **Menu** has save
states, fast forward, sound and reset. The button next to it pauses the game and resumes it. Hold ◀◀ to rewind and ▶▶ to fast forward.
A gamepad uses the standard layout under [Controls](#controls). Changing it, the controls file,
a hardware keyboard and the light gun are not supported on the phone.

The app saves when you leave it. Choose **Continue** when you select the game again. If the game has written a newer battery save since then, it starts from
that save instead. Games play sound in the phone's silent mode too, and music or an audiobook from another app plays on beside them. The library's music stays off while another app plays. Use the volume buttons, **Menu > Sound On or Off**, or **Menu > Volume**, which
changes only the games, so that they fit beside the other app. The app remembers it.

## Your games

Importing a cartridge or dropping one on the window highlights it in its console list.
Select it to start playing. On iPhone, Import also selects the new copy without starting it.
The desktop player copies a cartridge to
`~/Library/Application Support/Ectoplasm/Games` on macOS or
`~/.local/share/ectoplasm/games` on Linux, with the saves next to it. From then on
the player uses the copy, so you can delete or move the original. New saves go next to
the copy. **Games > Show Games in Finder** opens the folder. Back it up to keep your
progress, and delete a game there to take it off the list. A cartridge given on
the command line plays from where it is and is not copied.

A copy in the player's folder takes less space than the original. The first time you add or play a game,
padding is left out and the rest is compressed, without any loss. The result is compared with the original before it
takes over. Small games take a moment and the largest about 12 seconds on an Apple M4, with a bar that shows how far it is. **Escape**, or
**Not Now** on an iPhone, leaves the game as it is until the next time. Saves are not touched. Such a copy only
works in Ectoplasm. This gives back the original:

```sh
./target/ectoplasm --unpack "$HOME/Library/Application Support/Ectoplasm/Games/game.3ds" original.3ds
```

On a Mac a new copy shares its space with the original at first. To gain space there, delete the original after adding the game.

The library plays a quiet, original 24-second loop that stops before gameplay.
Select **Home music** in the desktop library or **Settings > Home Music** on
iPhone to turn it off or back on. The app remembers your choice. To use your
own loop, put a PCM WAV named `home.wav` (up to 16 MiB) in the games folder
or in Ectoplasm in Files on iPhone. Remove it to restore the built-in track.

The corner of the library's picture shows the version you have. A copy built from source says **dev build** there on a computer.

Home, the first screen, has **Library** for all systems and **Recently Played** for games with automatic
states, newest first. In the library, choose a system to see its games. Game Boy and Game Boy Color share a list. Use the arrows
and Return, click a row or a button along the bottom, or use the D-pad and the bottom face button. Escape
or the right face button goes back as far as Home, and never closes the app. **O** opens a file. During play, return to
the library with **Games > Library** on Mac or **Ctrl-G** on Linux.

Closing the window or switching games saves the exact moment. When you pick
a game with an automatic state, **Continue** restores that moment. **Power On**
starts from the cartridge's battery save. A newer battery save always takes
precedence. The built-in game has no automatic state. An explicit
`--play ROM` goes straight to that game and tries to continue it.

## Paired devices

Two devices that are paired hand your game over when both have Ectoplasm open on
the same network: a Mac, a Linux computer or an iPhone, in any combination.

1. Choose **Devices > Pair with Other Device** on a Mac, **Menu > Pair with Other
   Device** on the phone, or press Control-P on Linux. Do it on one device or both.
2. Scan the square on the Mac with the phone's Camera app, or type the code of one device on the other.

Once is enough. While both are open, each sends the other its game a few
seconds after you stop pressing buttons, or when you leave the app. The next time
you use the other device, it asks whether to go on from there. **Continue** first
keeps that device's own save and state with `.bak` added. **Not Now** goes on with
what is there. If you played on both apart, the question says so. A game
that the other device lacks comes along.

3DS games are too large for that. The other device first asks whether to copy the game, with its size.
Keep Ectoplasm open on both until it is there. A copy that breaks off goes on where it stopped the next time you
play that game there. 3DS progress is sent while the game is paused, or when you leave it.

A device can only send while it is open. To take a game along, open Ectoplasm on
the phone before you leave. After playing on the way, open it once at home. The
phone cannot do this in the background.

The code is random and works once. Everything sent afterwards is encrypted with a
key that only the two devices have, in `.devices` in the games folder. Keep that file private.
Before you pair a device nothing is sent or looked for. While the player is open
later, others on the network can see that Ectoplasm is there under a random number.
**Forget Paired Devices** ends it on that device. Different versions of Ectoplasm
may not read each other's exact moment. Then the game starts from its battery save.

Some guest networks keep devices apart. On Linux this needs `avahi-daemon` and
`libavahi-compat-libdnssd1`, and a firewall must let the player in.

## Controls

On a computer, open **Settings** in the library, or press **Command-,**
on a Mac or **Ctrl-,** elsewhere during play. Choose a system, then a physical
gamepad button and the input it should send. The two assignments swap so
every input stays available. **Restore defaults** resets just that system.
Both players share its layout. Keyboard keys stay the same. The layout is
applied before the bindings in `controls.conf`.

Put your own choices in `~/Library/Application Support/Ectoplasm/controls.conf`
on macOS or `~/.config/ectoplasm/controls.conf` on Linux,
or set `ECTOPLASM_CONTROLS` to another path. The file is read when the player
starts. List only what you want to change. This prints the controls in use, in
the same format.

```sh
./target/ectoplasm --controls
```

```ini
preset = arrows
b = z c
mute = none
reset = f5

[Xbox Wireless Controller]
a = pad.b
b = pad.a
```

The `arrows` preset uses the arrow keys, X/Z for A/B, A/S for L/R, Return for
Start and Backspace for Select. The default preset is `wasd`. A preset replaces
the choices above it, so put it first.

- **Actions:** `up down left right a b l r start select mute pause step reset quit
  save_state load_state undo_load previous_slot next_slot
  fast_forward fast_forward_lock fast_forward_speed rewind x y frame_limit`. The second
  player's are `p2.a p2.b p2.select p2.start p2.up p2.down p2.left p2.right p2.l
  p2.r p2.x p2.y`. `quit` leaves the game for Home.
- **Keys:** any unshifted character, or `up down left right return tab space
  backspace escape shift control option` and `f1` to `f12`.
- **Gamepad:** `pad.a b x y l1 r1 l2 r2 l3 r3 menu options up down left right`,
  each written with its own `pad.` prefix. The left stick also acts as the D-pad.
  A second gamepad uses `pad2.` instead.

Listing a key replaces an action's keys and keeps its gamepad buttons, and the
reverse. Use `none` to clear both. Lines under a `[controller name]` apply only
while that gamepad is the one used most recently. Comments start with `#` on
their own line. The player refuses to start if a name is unknown or one input
is bound to two actions. Shortcuts with Command always belong to the menu.

By default A, B, L1, R1, Menu
and Options act as A, B, L, R, Start and Select. Replay letters never change.

NES and Super Nintendo games can have two players. A second gamepad works at
once. To share the keyboard, choose keys such as `p2.a = ;` that no other action
uses. For NES light gun games, aim with the pointer and click to fire. The gun
is plugged in by the first click.

## Headless mode

Without `--play`, the same binary writes a 240×160 PPM to stdout. It defaults
to the original color pattern cartridge and a budget of 4,000,000 clocks. The
image comes from the last completed display frame. The game may have already
changed VRAM for its next frame.

```sh
./target/ectoplasm > target/frame.ppm
./target/ectoplasm --demo-rom > target/demo.gba
./target/ectoplasm target/demo.gba 4000000 > target/replay.ppm
cmp target/frame.ppm target/replay.ppm
./target/ectoplasm target/paddle.gba 561792 > target/serve.ppm
sips -s format png target/serve.ppm --out target/serve.png
```

## External games and battery saves

Use an uncompressed cartridge image (up to 32 MiB). No separate BIOS file
is needed. For example, download [2048-GBA](https://basil-termini.itch.io/2048-advance)
and run the player from this directory after building it.

```sh
./target/ectoplasm --play "$HOME/Downloads/2048.gba"
```

Use J to advance, WASD to move, and Return for Start. A game decides when
to save. The player atomically writes changed cartridge storage next to the
ROM after a frame. For example, `2048.gba.blood.sav` stores 2048-GBA's SRAM.
Keep a ROM that you play from the command line in a writable folder and back up important progress. The player
rejects an unexpected save length. Reset preserves battery memory.

SDK markers select Flash (64 or 128 KiB) or serial EEPROM (8 KiB backing
file for both sizes). The fallback is 32 KiB SRAM. Detection and protocol
support are incomplete. Keep other emulators' saves separate.

## Game Boy cartridges

```sh
./target/ectoplasm --play "$HOME/Downloads/game.gb"
./target/ectoplasm --replay game.gbc 600:- 4:t 120:- > title.ppm
```

Game Boy and Game Boy Color games are recognized by their header. Games made
for either console run as on a Color, and older ones appear in shades of gray.
Boards without a mapper and MBC1, 2, 3 and 5 are supported. A cartridge clock
counts only while the game is running here and is stored in the last five bytes
of the save. There is no link cable, rumble or tilt sensor.

## NES cartridges

```sh
./target/ectoplasm --play "$HOME/Downloads/game.nes"
./target/ectoplasm --replay game.nes 600:- 4:t 120:- > title.ppm
```

The console is chosen from the file's iNES header, not its name. NTSC timing
is used unless the header asks for PAL, which many files leave out.
Boards 0–5, 7, 9–11, 19, 24, 26, 28, 34, 66, 69 and 71 are supported, with the extra sound channels some of them have, and the
player names the board when it refuses another one. Battery saves, save states,
fast forward and rewind work as they do for GBA games. `--probe` and
`--diff-mgba` are for GBA only.

## Super Nintendo cartridges

```sh
./target/ectoplasm --play "$HOME/Downloads/game.sfc"
./target/ectoplasm --replay game.sfc 600:- 4:t 120:- > title.ppm
```

LoROM, HiROM and ExHiROM cartridges are recognized by their internal header,
with or without the 512 bytes some copiers add. European cartridges run at PAL
speed, 50 pictures a second.
Super FX and SA-1 cartridges work too, though no commercial one has been tried. Those with another extra processor are refused with
the name of the chip. In replays, `x` and `y` press X and Y.

The picture is always 256×224. The high-resolution modes blend each pair of
half-width pixels, interlaced pictures show one field at a time, and games
that draw 239 lines show the middle 224.

## Nintendo 3DS cartridges

```sh
./target/ectoplasm --play "$HOME/Downloads/game.3ds"
```

This is new and has only been tried with *Ocarina of Time 3D*, *Majora's Mask 3D* and the first chapters of *Fire Emblem Fates* on a Mac with Apple silicon. Other games may well stop. Tilting the console does nothing. The cartridge must be decrypted,
as a `.3ds`, `.cci` or `.cxi` file. The iPhone app plays them too, [with touch controls](#3ds-games-on-an-iphone).

When a game asks for a name, a keyboard covers the lower screen. Click or touch its keys, or type on
the computer. Return means OK, and Escape means Cancel where the game offers that. Until the keyboard closes, keys type
letters and do not pause, save or control the game.

The window shows both screens. Click or drag on the lower one to touch it.

| 3DS | Key | Gamepad |
|---|---|---|
| Circle pad | W / A / S / D | Left stick |
| D-pad | Arrow keys | D-pad |
| A / B / X / Y | J / K / H / L | A / B / X / Y |
| L / R | U / I | L1 / R1 |
| Start / Select | Return / Shift | Menu / Options |

Save inside the game, as on the console. The player keeps everything a game
has saved in one file next to the cartridge, such as `game.3ds.blood.sav`.
[Save states](#save-states) work as for other games, and one takes about 40 MB.
[Rewind](#fast-forward-and-rewind) goes back in steps of half a second. [Paired devices](#paired-devices)
share these games too.
The bar at the bottom stays away, because games have touch buttons there.

### 3DS games on an iPhone

Import the cartridge under **Games**, or copy it into the Ectoplasm folder with the
Files app. Both screens show one above the other, upright or sideways. Touch the lower one
as on the console. Slide the round pad on the left to move. The small D-pad is
next to it, or below it and larger when the phone lies sideways. With a gamepad, the left stick
is the circle pad.

The game pauses while the app is out of sight. The app then writes the automatic
state, so you can close it and go on later.

**Menu > Screens** has three layouts, which the app remembers:

- **Same Size** shows both screens alike.
- **Large Top Screen** makes the lower one smaller. This helps most when the phone lies sideways.
- **One at a Time** shows one screen, and the button with two arrows at the top changes to the other.

When the phone cannot keep up, the game leaves out drawing some pictures, so that it and its
sound go on at full speed. If that is not enough, the sound gets slower without a change
in pitch. A [frame limit](#frame-limit) changes this.

A [performance bar](#performance-bar) can show how fast the game runs.

### Speed of 3DS games

```sh
./target/ectoplasm --speed game.3ds
```

This runs the first minute of the game twice, as fast as it can and without input. It
prints the average pictures per second, the slowest second, and how fast it is
without drawing dots. The console shows 60.

To run it on an iPhone that is connected to a Mac, with a cartridge in the app's folder:

```sh
xcrun devicectl device process launch --console --device PHONE io.github.jklafka.ectoplasm.ios --speed game.3ds
```

## Save states

| Action | Default key |
|---|---|
| Save / load the current slot | T / G |
| Undo the last load, or redo it | B |
| Previous / next slot | [ / ] |

A state stores the whole machine, so it resumes exactly where you left off.
On a Mac, **States > Save To** and **States > Load From** list every slot with the
time it was saved. The iPhone's menu has the same lists. The slot you choose
there is also the one that the keys use next.

Slots 1 to 10 are yours. Slot 0 is written when you quit, and the one before it
is kept with `.bak` added. A game goes
on from it the next time you play it. States sit next to the ROM as
`2048.gba.blood.state1` and so on. The built-in game has no file, so it has
no states. The window title shows the slot and the result for a moment.

Loading a state also restores the battery save from that moment. If the game
has saved since then, the player first copies its newer save to
`2048.gba.blood.sav.bak`. Undo is kept only until you quit.

A state works only with the same ROM and state format version. The player
rejects anything else, or a damaged file, and leaves the game running. Use the
game's own saves for progress you want to keep across Ectoplasm updates.
Each state includes its picture, except those of Nintendo 3DS games.

```sh
./target/ectoplasm --state-image 2048.gba.blood.state1 > target/state.ppm
```

## Frame limit

A game can show fewer pictures a second. It and its sound keep their normal speed. Choose
**View > Frame Limit** on a Mac, **Menu > Frame Limit** on an iPhone, or press O for the next choice.
The player remembers it for each game, in a small file such as `game.gba.blood.frames`.

- **Automatic** leaves out pictures only when a 3DS game falls behind.
- **60 (Every Picture)** never leaves one out. A device that is too slow then slows the game down.
- **30** and **20** show at most that many. For 3DS games this saves work, so a phone stays cooler
  and a heavy game runs more evenly. Many of them, such as *Ocarina of Time 3D*, make only 30
  pictures a second by themselves, so there only 20 makes a difference.

Older consoles draw so quickly that a limit saves little. Their games often blink things on every second
picture to make them look see-through, and a limit can make those vanish.

## Performance bar

Two lines at the top of the picture can show how hard everything works. Each has its own switch:
**View > Console Performance** and **Mac Performance** on a Mac, **Menu > Performance** on an iPhone, and
Ctrl-1 and Ctrl-2 on Linux and Windows. **Settings** on a computer has both too. They change once a second.

| Console | Meaning |
|---|---|
| Speed | Pictures of the console's time that passed in a second, and how many make full speed |
| Shown | Pictures that really came to the screen |
| CPU | How much of the time the console's processor was busy. This is an estimate |
| Sprites | On older consoles, moving objects that touch the screen |
| Triangles, RAM | On the 3DS, triangles in each picture, and memory the game has taken |

| Device | Meaning |
|---|---|
| CPU | Processor cores that Ectoplasm keeps busy |
| RAM | Memory it uses |
| Heat | Normal, warm, hot or critical, as the system reports it. macOS and iPhone only |
| Battery | What is left, and after two steps down, how much an hour would use |

An iPhone gives apps no temperature in degrees and no load of its graphics chip.

## Fast forward and rewind

| Action | Default key |
|---|---|
| Fast forward while held | Tab |
| Lock fast forward on or off | F |
| Choose 2x, 4x or maximum speed | V |
| Rewind while held | ` (backquote) |

Fast forward starts at 4x. Its sound is faster and higher too. A demanding game may run slower than
the chosen speed. Rewind goes back at about three times normal speed,
silently, in steps of six frames. It crosses resets and loaded states, and
play continues from wherever you let go. Battery saves are not written while
rewinding. When play resumes, the save file goes back to match that moment.

History uses up to 64 MB of memory, about two minutes in Skyland. Busier games
get less. 3DS games go back in steps of half a second. *Ocarina of Time 3D* keeps about 25 seconds, and rewind
takes about 55 MB more there. Set `ECTOPLASM_REWIND_MB` to change the limit, or to 0 to turn
rewind off.

## Reproduce a game session

Headless runs start with fresh cartridge storage and leave existing saves
alone. Both commands write the image to stdout and diagnostics to stderr.
The probe reports the PC, status, registers, display and interrupt state,
DMA channels and the last 16 instruction addresses with current memory values.

```sh
./target/ectoplasm --probe game.gba 60000000 > boot.ppm 2> boot.log
./target/ectoplasm --replay 2048.gba 240:- 3:j 120:- 3:t 60:- 3:j 90:- \
  4:w 30:- 4:a 30:- 4:s 30:- 4:d 90:- > board.ppm 2> board.log
```

Each replay token holds the named keys for the given number of frames.
Use lowercase WASD, J/K and U/I, with `t` for Start, `h` for Select, `x` and
`y` for X and Y, and `-` for no buttons. For example, `18:dj` holds Right and A together.
Capitals are the second player's buttons. For the NES light gun, `10:-@120,80!`
aims at a pixel and `!` holds the trigger.

For Nintendo 3DS cartridges there is `--ctr` instead, which writes both screens as one
picture. WASD moves the stick and in capitals the D-pad, and `@X,Y` touches
the lower screen. It starts with the saves next to the cartridge, but writes
them only with `save` at the end. `log` there lists what the game asks of the system,
`sound` writes everything that was heard as a WAV file instead of the picture, and
`skip` leaves out every second picture. With `state` each step goes on from a save state of the one before. The mark
of the machine printed at the end must stay the same.

```sh
./target/ectoplasm --ctr game.3ds 400:- 5:t 100:- 4:-@160,120 60:- > screens.ppm
```

## Compare with mGBA

The optional `--diff-mgba` command plays the same input sequence in Blood
and an mGBA libretro core, starting both with fresh saves. It compares all
38,400 pixels on every frame at five bits per color channel. Only this command
loads a reference library. **Use an absolute path to a trusted native build.**
The library runs inside the player process.

Build the [tested libretro revision](https://github.com/libretro/mgba/tree/0756cfb071bf1031b60777cfa02efa360a015c32)
with CMake, or supply your own macOS build. From the repository root,
with CMake and Git on PATH, the following commands build it under target.

```sh
git clone https://github.com/libretro/mgba.git target/mgba
git -C target/mgba checkout 0756cfb071bf1031b60777cfa02efa360a015c32
cmake -S target/mgba -B target/ref -DBUILD_QT=OFF -DBUILD_SDL=OFF \
  -DBUILD_LIBRETRO=ON -DCMAKE_BUILD_TYPE=Release -DUSE_FFMPEG=OFF \
  -DUSE_DISCORD_RPC=OFF -DUSE_LUA=OFF -DUSE_SQLITE3=OFF -DUSE_LIBZIP=OFF
cmake --build target/ref --target mgba_libretro
./target/ectoplasm --diff-mgba "$PWD/target/ref/mgba_libretro.dylib" 2048.gba \
  240:- 3:j 120:- 3:t 60:- 3:j 90:- 4:w 30:- 4:a 30:- 4:s 30:- 4:d 90:- \
  > target/mismatch.ppm 2> target/compare.log
```

A match returns zero and leaves the image empty. A difference returns one.
mGBA blends colors at eight bits, so results can be one step off. The first
frame with a larger difference is written as three panels showing Blood, mGBA
and the changed pixels in red, and `beyond_rounding` counts such frames. The log gives a one-based frame number, zero-based
coordinates, the two colors, the Blood CPU trace and total differing frames.
Execution failures also return one. Invalid arguments or library errors return
two. Use the log to distinguish failures. This is a video comparison. It does
not establish CPU, audio or save equivalence.

## Timing, sound and limits

The scheduler tracks Game Pak wait states, sequential fetches, branch refills,
DMA stalls and timer overflows. It captures each scanline before HBlank DMA
and presents completed frames at VBlank, when the next input is also read.
Instructions take effect after their fetch. The cartridge prefetch buffer,
multiplies, shifts and block transfers have their own costs. DMA, interrupts,
timers and the common BIOS calls take the time measured on a console. Video
memory contention is not modelled.

The Blood mixer combines timer-driven Direct Sound A/B FIFOs with the two
square channels, wave channel and noise channel in a 32,768 Hz stereo stream.
Length, volume envelope and pitch sweep are included. Tones are sampled once
per output step, so very high notes can sound harsher than on hardware. The
player queues the stream through SDL3 and changes speed by at most
half a percent to keep the queue level steady. Mute affects only playback.
Headless diagnostics include stereo sample count and peak.

All six picture modes support sprites, windows, color effects, mosaic and
scaling. The BIOS calls for music and multiplayer are missing. Most games carry
their own music code. See the [test results and roadmap](../ROADMAP.md).
