# Ectoplasm compatibility roadmap

The [macOS player](docs/GUIDE.md) runs external ROMs. These results describe
specific builds and checkpoints. Replays start with fresh cartridge storage.

The [Windows player](installation.md#windows) is experimental. Local play is the first target.
Device pairing and the optional mGBA comparison are unavailable on Windows.

## Consoles

Each console is written from scratch in Blood and plugs into the `Console`
trait in `src/console.blood`. The player, controls, save states, fast forward
and rewind are shared.

| Console | State |
|---|---|
| Game Boy Advance | Playable. See the checkpoints below. |
| NES | Playable. Boards 0–5, 7, 9–11, 19, 24, 26, 28, 34, 66, 69 and 71. |
| SNES (NTSC) | Playable without extra cartridge processors. |
| Game Boy and Game Boy Color | Playable. One commercial game of each played through its opening and saved. See below. |
| Nintendo 3DS | Experimental. The openings of three games were played. Decrypted cartridges only. See the [3DS plan](#nintendo-3ds-plan). |

### NES results

The CPU matches all 8,991 lines of the `nestest` log, including cycle counts.
In the [NES test ROM collection](https://github.com/christopherpow/nes-test-roms)
all ROMs in `instr_test-v5`, `instr_misc`, `instr_timing`, `cpu_interrupts_v2`,
`ppu_vbl_nmi`, `ppu_open_bus`, `apu_test`, `sprite_hit_tests`,
`sprite_overflow_tests` and `mmc3_test_2` 1 to 5 pass. Run one with
`--replay ROM 1700:-`. The result is printed after the registers.

Mega Man 2 (USA, board 1) reaches Wood Man's stage, where walking, jumping,
shooting and enemies work. The replay starts with
`600:- 4:t 120:- 4:t 200:- 4:t 200:- 4:d 30:- 4:t 700:-`.

### NES follow-ups

- `double_2007_read` prints a result the test does not list. Two reads of
  video memory in consecutive cycles are not modelled.
- The MMC6 and alternative MMC3 interrupt variants are not modelled.
- Four board 11 demos in `other/` (`fceuxd`, `nestopia`, `nintendulator` and
  `test001`) show a grey screen. The cause is not known yet.
- PAL timing, the second controller and the light gun have synthetic tests only.
  No game that needs them was available.
- Boards 19, 24, 26 and 69 have synthetic tests only. No cartridge that uses
  them was available. For board 5 the `mmc5test`, `mmc5exram` and `firefly`
  ROMs draw sensible pictures, but there was no reference to compare with. Its
  split screen and the relative loudness of all extra channels are unchecked.
- `other/test28` reports a bus conflict on board 28. It expects bank 0 where the
  documented bank formula gives bank 30. The `Streemerz` bundle's menu works.
- The Sunsoft 5B noise and envelope units are left out.
- Boards 21 to 25 other than 24, 85 and the rarer ones are not supported.
- Mega Man 2 is the only commercial game tested, headless. Sound has been
  measured, not compared with a recording.
- No battery save has been checked with a real NES game.

### SNES results

The 65C816 matches the public
[per-instruction vectors](https://github.com/SingleStepTests/65816) for up to
150 cases of each opcode in both modes, 76,203 in all, including cycle counts.
The block moves, WAI and STP are only partly checked by them. The SPC700
matches [its vectors](https://github.com/SingleStepTests/spc700) for 38,400
cases, apart from the cycle counts of SLEEP and STOP.

Of the [PeterLemon test ROMs](https://github.com/PeterLemon/SNES), all CPU,
SPC700 and bank tests report PASS except `CPUMSC`, which stops the processor
on purpose. After 200 frames, 50 screens match the author's screenshots
exactly, and `MosaicMode3` does with L held. The others are animated, scrolled
by hand or 512 pixels wide. Of the 58 Super FX screens 55 match exactly. The
other three, `PlotPixel` at 256×192, start two lines later than their
screenshots but use the same display table as demos that match.

| Cartridge | Observed result, headless |
|---|---|
| Mega Man X (USA, revision 1) | Plays the first stage. Running, jumping, charged shots, enemies and damage work. Start with `500:- 4:t 120:- 4:t 120:- 4:t 150:- 4:t 1000:-`. |
| Super Castlevania IV (USA) | Enters a name and reaches block 1-1. Start with `600:- 4:t 120:- 4:t 200:- 4:j 30:- 4:t 60:- 4:t 1500:-`. |
| Super Mario World (USA) | Plays Yoshi's House and the start of Yoshi's Island 2. The map, message boxes, running, jumping, stomping, losing a life and starting over work. Start with `900:- 6:t 90:- 6:j 90:- 6:j 90:- 6:j 1000:- 6:j 400:-`. |
| A Link to the Past (USA) | Plays the opening up to walking and the item menu in Link's house. A new file is still there on a fresh start. Saving during play was not reached. |

### SNES follow-ups

- Super FX games have not been tried, since none were available. The chip's
  timing is estimated from its memory speeds, not measured.
- SA-1 games have not been tried either. The registers follow public
  documentation and have synthetic tests. The public
  [speed test](https://github.com/VitorVilela7/SnesSpeedTest) runs, with these
  speeds in MHz beside those its author expects:

  | Console uses | SA-1 uses | Here | Expected |
  |---|---|---:|---:|
  | WRAM | ROM | 10.07 | 10.06 |
  | ROM | ROM | 5.19 | 5.43 |
  | WRAM | internal memory | 10.74 | 10.74 |
  | WRAM | shared memory | 5.37 | 5.37 |
  | internal memory | internal memory | 3.80 | 3.74 |
  | shared memory | shared memory | 2.77 | 2.68 |
  | line DMA from ROM | ROM | 8.65 | 8.53 |
  | line DMA from WRAM | ROM | 10.07 | 10.74 |

  SA-1 copies finish at once and stall its processor, which the hardware
  lets run on. The bit reader and the tile conversions were never run by a
  real program.
- Extra processors: DSP-1, CX4 and others are refused.
- Lines are drawn in one step, so register changes in the middle of a line
  are missed. Video memory can be written at times the hardware forbids.
- PAL timing and the second controller have synthetic tests only. The mouse and
  the Super Scope are missing.
- Sound has been measured with synthetic samples and heard to be present, not
  compared with a recording. No battery save has been checked with a real game.

### Game Boy results

- The processor matches 74,700 of 75,000 public SM83 vectors. The other 300 are
  HALT and STOP, which the vectors count for longer.
- Blargg's `cpu_instrs`, `instr_timing`, `mem_timing`, `mem_timing-2`,
  `interrupt_time`, `halt_bug` and `cgb_sound` pass. `dmg_sound` passes 10 of 12.
- The final pictures of `dmg-acid2` and `cgb-acid2` match the author's
  references on every pixel.
- *Link's Awakening* (revision 2) and *Harry Potter and the Chamber of Secrets*
  were played from a new file. Battery saves load in a fresh machine and save
  states go on exactly. See the checkpoints below.

### Game Boy follow-ups

- Try more commercial games, and longer play. Only the openings of two were played.
- `dmg_sound` 09 and 12 fail. They read and write wave memory while it plays on
  the first Game Boy.
- The first Game Boy's sprite memory bug is not emulated, so most of `oam_bug`
  fails.
- A line is drawn in one step, so register changes in the middle are missed.
  Sprites do not lengthen the drawing part.
- Link cable, MBC6, MBC7, HuC1, HuC3 and the camera are missing. Gray games
  do not get the Color's automatic palettes.

## Verified checkpoints

| Cartridge | Observed result |
|---|---|
| Built-in demo and paddle | Original image unchanged. Movement, serve, hit, miss, reset and frame stepping pass. |
| The Lord of the Rings: The Third Age (B3AE, revision 00) | Won the Basic Tutorial battle with melee and ranged attacks and an enemy turn, then saved. A fresh machine given the 8 KiB EEPROM contents listed the saved game and loaded it into the War Room. Later battles remain unverified. |
| [2048-GBA](https://basil-termini.itch.io/2048-advance), revision 02 | The short replay reaches score 12 and the longer replay 176. After saving with Start, a fresh machine restored the board with all 38,400 pixels matching. |
| [Skyland](https://github.com/evanbowman/skyland-gba/releases/tag/2022.1.7.0), 2022.1.7.0 | Menu rendered and responded to navigation. Gameplay and saves remain unverified. |
| Fire Emblem: The Binding Blade | Played the first map's opening turns and suspended. A fresh machine given the SRAM contents resumed the chapter. |
| Pokemon FireRed, revision 1 | Started a game, walked around the bedroom and saved. A fresh machine given the 128 KiB Flash contents continued from there. |
| The Legend of Zelda: Link's Awakening, revision 2 (Game Boy) | Watched the opening, got the shield from Tarin and walked through the village. A fresh machine given the 8 KiB save listed the file and continued with the shield. |
| Harry Potter and the Chamber of Secrets (Game Boy Color) | Talked with Dobby and Ron, packed for school and flew off in the car to the Burrow. A fresh machine given the 8 KiB save loaded the game. This showed that copies to video memory have to go on where the last one stopped, which left most of each text box white before. |
| [Goodboy Galaxy demo](https://goodboygalaxy.itch.io/goodboy-galaxy-demo), English Chapter Zero | Advanced through dialogue and moved right from the starting ship onto the platform section. The full game remains untested. |

The external [GBA tests](https://github.com/jsmolka/gba-tests/tree/a7113b67e63f83a9b321696ddd7042ccfad6c881)
for ARM, Thumb, SRAM, Flash64 and Flash128 each rendered the passing message
after 84,268,800 clocks. The five PPMs matched byte for byte. EEPROM has a
synthetic serial transfer test and the Third Age save above. The later `unsafe` and `save/none` ROMs
pass as well. `nes` runs but reports a failure on test 1.

The [mGBA test suite](https://github.com/mgba-emu/suite) holds values measured
on a Game Boy Advance. Its scores here:

| Section | Passed |
|---|---:|
| Memory | 1552 of 1552 |
| I/O register reads | 130 of 130 |
| Instruction and BIOS timing | 2020 of 2020 |
| Timer count-up | 936 of 936 |
| Timer interrupts | 80 of 90 |
| Shifter, carry | 140 of 140, 93 of 93 |
| Multiply long | 52 of 72 |
| BIOS math | 615 of 615 |
| DMA | 1244 of 1244 |
| Serial registers, serial timing | 25 of 90, 0 of 4 |
| Miscellaneous edge cases | 2 of 12 |

The timer interrupt failures are timers that overflow on every clock. The
multiply failures are a carry flag that the manual calls meaningless. The
section on pictures is not scored by the suite and was not judged.

The picture code was compared with mGBA on random scenes: every layer, sprite,
mosaic, window and blend register random, in all six modes. Of 120 scenes per
feature, all match for backgrounds, sprites, both together, blending, and
mosaic on unrotated sprites. Windows match in all but 2. With everything at
once 195 of 240 match. The differences looked at are places where mGBA takes a
shortcut, such as blending against an already brightened background. Rotated
mosaic follows the screen grid here, while mGBA starts it at the picture's
edge. The scenes avoid known mGBA faults, listed in the pull request.

The BIOS calls for arctangent, bit unpacking, Huffman and differences give the
same results as mGBA on random data. The matrix and pitch calls round
differently from its floating point, by one step at most in the samples
checked by hand.

### Reproduction notes

Use the [replay example](docs/GUIDE.md#reproduce-a-game-session) for the score-12
board. Append six repetitions of `4:w 24:- 4:a 24:- 4:s 24:- 4:d 24:-` and
then `60:-` for the longer session. For the English platform demo, start
with `240:- 3:j 120:- 3:t 60:- 3:j 90:-`, repeat `4:j 30:-` 28 times and
finish with `60:- 80:d 18:dj 40:d`.

| Image | SHA-256 |
|---|---|
| The Third Age | `721d5d0339f4c97abcfafd1cf5886b955aee3927cd6700c85a20815f93463923` |
| 2048 | `6c6cfe318b1c724a29c5e08516a15e5ace354e32b2a04a08d388cfeb4c65ee58` |
| Skyland | `516f185f206366f9d44ed2df0d8afb2bc0e2f7d3adc2a2ed6e686c6c3eb4ac90` |
| Goodboy Galaxy demo | `8cf502fce94d74182cdac45ea6f04cd988e78b491f68fd9a7898f82aafeebc09` |

### The Third Age tutorial

Supply your own cartridge image. This sequence exercises nested timer and
scanline interrupts during a BIOS VBlank wait. Previously the outer wait
suspended the game midway through the first turn.

```sh
./target/ectoplasm --replay third_age.gba \
  240:- 4:j 180:- 4:t 120:- 4:j 90:- 4:t 120:- 4:t 120:- 4:t 120:- \
  4:t 120:- 4:t 120:- 4:t 120:- 4:j 90:- 4:j 90:- 4:j 120:- 4:j 90:- \
  4:j 120:- 4:j 150:- 4:j 120:- 4:j 60:- 4:j 60:- 4:j 60:- 4:j 60:- \
  4:j 60:- 120:- 4:j 50:- 4:j 50:- 4:j 50:- 240:- 4:j 60:- 4:d 30:- \
  24:w 30:- 4:j 60:- 4:s 20:- 4:s 30:- 4:j 60:- > tutorial.ppm
```

The whole sequence spans 3,374 frames. Against mGBA 1,164 frames differ, 643 of
them by more than rounding, and the final frame is identical. Of all frames,
3,149 match one of mGBA's at most two frames away.

This longer session has one more Start press before the battle. It wins the
battle and saves:

```sh
./target/ectoplasm --replay third_age.gba \
  240:- 4:j 180:- 4:t 120:- 4:j 90:- 4:t 120:- 4:t 120:- 4:t 120:- 4:t 120:- \
  4:t 120:- 4:t 120:- 4:t 120:- 4:j 90:- 4:j 90:- 4:j 120:- 4:j 90:- 4:j \
  120:- 4:j 150:- 4:j 120:- 4:j 60:- 4:j 60:- 4:j 60:- 4:j 60:- 4:j 60:- \
  120:- 4:j 50:- 4:j 50:- 4:j 50:- 240:- 4:j 60:- 4:d 30:- 24:w 30:- 4:j \
  60:- 4:s 20:- 4:s 30:- 4:j 60:- 4:j 60:- 4:j 90:- 4:j 60:- 8:w 30:- 8:w \
  30:- 8:w 30:- 4:j 180:- 4:j 90:- 4:j 90:- 4:j 90:- 4:j 90:- 4:j 90:- 4:j \
  90:- 8:d 30:- 8:s 30:- 8:s 30:- 8:s 30:- 8:s 30:- 4:j 90:- 4:j 90:- 8:w \
  30:- 8:w 30:- 8:w 30:- 8:w 30:- 8:w 30:- 8:a 30:- 4:j 120:- 4:j 120:- 4:j \
  120:- 4:j 120:- 4:j 120:- 4:j 120:- 4:j 120:- 4:j 120:- 4:j 120:- 4:j \
  120:- 4:j 120:- 4:j 120:- 4:j 120:- 4:j 90:- 4:j 90:- 8:w 40:- 4:j 120:- \
  4:j 120:- 4:j 120:- 4:j 120:- 4:j 120:- 4:j 120:- \
  > victory.ppm
```

It spans 7,780 frames. Against mGBA 4,255 frames differ, 3,637 of them by
more than rounding. The final frame is identical. The steady differences start
with the battle near frame 2,600. Most sampled frames there differ in no
pixels or a few hundred. Loading takes a different number of clocks in the two
emulators, so animations start a frame or two apart.

## Differential results

Using the [documented reference build](docs/GUIDE.md#compare-with-mgba), 25
frames without input matched exactly for the hello, shades, memory and BIOS
cartridges. Stripes differed on the first frame only. The ARM and Thumb ROMs
reported success in Blood, but their results differed from the reference
on 24 of 25 frames. The reference displayed ARM failure 522, a block store
with its base register in the list. Verify the behavior on hardware before
changing the CPU to match another emulator.

The same 715-frame sequence from the guide was used for all three games.
The numbers include every mismatched frame, even when the screens later
agree. They are reproducible checkpoints, not compatibility scores. mGBA
blends at eight bits per channel, so some frames differ only by rounding.

| Cartridge | First differing frame | Differing frames | Beyond rounding | Different pixels on last frame |
|---|---:|---:|---:|---:|
| 2048-GBA | none | 0 | 0 | 0 |
| Skyland | 16 | 178 | 111 | 50 |
| Goodboy Galaxy demo | 17 | 88 | 7 | 0 |

The English platform demo above runs for 1,669 frames. It adds no further
differences, and its final frame is identical too.

Skyland's differences after the menu are its clouds. They scroll by measured
time, which differs from mGBA's by a fraction of a frame. All but 52 of the 715
frames match one of mGBA's at most one frame away.

mGBA's own timing is an approximation. Where the two disagree, the measured
values in the test suite above decide.

## Save states

Six Skyland checkpoints between frames 37 and 700 were saved and loaded into a
fresh machine. The next 60 frames matched the original in sound, and the whole
hardware state matched at the end. Save states of Flash and EEPROM games
have only synthetic coverage.

## Rewind cost

In 900 Skyland frames with input, 149 snapshots used 7.1 MB. The run took
2.50 seconds with rewind and 2.44 without. 3DS games have their own way to rewind. See the
[3DS plan](#nintendo-3ds-plan).

## Speed

Seconds of processor time for 2,000 frames, about 33 seconds of play, on an
Apple M4. The app is built with `--lto=full`.

| Game | Before | Now | Times real speed |
|---|---:|---:|---:|
| Pokemon FireRed | 5.6 | 2.3 | 15 |
| Skyland | 3.7 | 2.4 | 14 |
| The Third Age | 2.7 | 1.7 | 20 |
| Super Mario World | 2.5 | 2.2 | 15 |
| A Link to the Past | 1.9 | 1.8 | 19 |
| Mega Man X | 1.9 | 1.7 | 20 |
| Mega Man 2 | 1.2 | 1.2 | 29 |

A short loop that changes nothing is run twice. If both passes leave the same
registers, the remaining whole passes before the next hardware event are
skipped. In nine games, 468 pictures taken along the way were the same as in
the slower build.

## Tones

A cartridge that plays 22 square, wave and noise settings was recorded here and
in mGBA, on Game Boy Advance and Game Boy. Pitch, envelopes, sweep, length and
relative loudness agree. So do the music of FireRed and Fire Emblem, within
about 1 dB on average below 8 kHz. Overall this emulator is a third quieter. At some
noise settings mGBA is quieter than at neighboring ones, which was taken for an
error there. None of it was compared with a console.

## Interrupts during BIOS calls

Interrupts can come in the middle of a long BIOS call, as on the console.
Before, unpacking graphics held them back for up to five frames. The music
interrupt came late, the sound hardware played on past the end of its buffer,
and skipping a scene in Fire Emblem or FireRed made a tearing sound. In 4,184
frames of Fire Emblem, 35 VBlank interrupts were late before and one at power on
is now. The loud bursts at those moments are gone from the recording. The call's
results still appear in memory at its start.

## Mac and Linux player

Both use the same SDL3 code. In a real Mac window, made-up events tested the
menus, keys, focus, the bar, the light gun and quitting. The finished app opened a
cartridge from Finder, played it and saved its state on quit. The first release,
v0.1, still has the older AppKit window. v0.1.1 is the first with this one.

CI builds it on Debian 13 and runs the built-in game on an invisible X11
screen. The window appears, a held key moves the paddle and Escape returns to Home. On a
Mac the same SDL3 code was driven with made-up events, including two gamepads.
Fed 0.2% too fast, a real sound device settled at 15 to 44 ms of waiting sound.

The installed Mac app looks for a new version at launch and every four hours. It restarts into
it only from the top list of the library shown at startup, before any game, and only when its
window is in front. Copies in a scratch folder and a local release server showed the restart, no
restart with a game open, and a restart that waited until the window came to the front. The
four hour timer itself was not waited for.
The library shows its own version. While a newer one downloads the library and the title of a running game say so.
A slow local server showed every step on a Mac. A test covers a finished and a failed download. Linux, Windows and the
iPhone show the version too, but do not update themselves. Not tried: the title during a real game.
Before a restart a notice counts down ten seconds and can be put off. Tests cover the count, and a copy in a scratch folder
showed the notice, the restart and staying after Escape.

A setting lets a game go on behind other apps. In a real Mac window with made-up events the built-in game kept
its 60 pictures a second while the app was hidden, and stood still with the setting off. Hidden windows are not
drawn. Not tried: hours in the background, and a 3DS game there.

Not tried: a real Linux desktop, Wayland, a real gamepad, audible sound, the
open dialog, and the mGBA comparison on Linux.

## Games folder and continuing

Opened cartridges are copied to the player's own folder with their saves.
The library groups games by system, lists recent automatic saves and offers
to continue or power on. On computers only, controller layouts are saved
separately per system. Synthetic tests cover copying, equal names and button swaps.
On a Mac, Fire Emblem opened as Finder does came back on the menu it was closed on, and the original files did not change. CI
closes and continues the built-in game on Linux.

Not tried: clicking the Games menu by hand. A program checked its entries and
what they open.

## Smaller games

Cartridges in the player's folder are cut into pieces of 64 KB, and each is compressed by code in Blood. A game reads
only the pieces that it needs. An independent program unpacked every 50th piece of the two larger games below and found the original.

| Game | Before | After | Time on an Apple M4 |
|---|---|---|---|
| Fire Emblem Fates | 2,147 MB | 1,717 MB | 12 s |
| Majora's Mask 3D | 1,074 MB | 599 MB | 4 s |
| Ocarina of Time 3D | 537 MB | 343 MB | 3 s |
| Fire Emblem: The Binding Blade | 16.8 MB | 6.0 MB | 0.2 s |

The three 3DS games ran for 1,500 to 1,800 frames from both files with the same machine and picture. *Majora's Mask* and *Fates* needed under
1% more processor cycles. In the iPhone simulator the bar was seen and the game started after it. Not measured: the time on a real iPhone.

## Paired devices

Synthetic tests cover the encrypted channel, codes, pairing, both answers to
progress on two sides, backups and damaged messages. On one Mac, two copies of the
player found each other over the real network. They paired through their panels,
one sent a 16 MB game, and the other went on from its picture. CI pairs two players on Linux by typing the code.

Not tried: two separate machines, a real iPhone, scanning with its camera (the
square was read by a program), and a Mac with a Linux computer.

## iPhone app

CI compiles it for a phone and plays the built-in game in the iPhone 16 Pro
simulator: touch in both orientations, the menus, a save state, and going on
after the app was ended. On Linux the emulator library was called from a second
thread, and a continued game showed the frame it had stopped on.

Gamepad remapping was taken out of the iPhone app. Customizing the layout of the
touch controls is an idea for later.

On an iPhone 16 Pro Max the player tried *Ocarina of Time 3D* by hand. See the
[3DS plan](#nintendo-3ds-plan). Not tried: a gamepad, and phone calls or other interruptions.

## Frame limits

Each game remembers its own limit: automatic, 60, 30 or 20 pictures a second. In a window without a screen
the paddle game and the start of *Ocarina of Time 3D* showed exactly that many. In the forest *Ocarina* makes 30 by itself. There a
limit of 20 needed 29% fewer processor cycles, and one of 30 changed nothing. In the iPhone simulator the menu
sets it. Not tried: how the limits look and how much cooler they keep a real iPhone.

## 3DS drawing on the graphics chip

On Apple devices the graphics chip draws the dots of 3DS triangles, with the same whole-number steps as
`src/ctr_raster.blood`. The processor still draws where there is no such chip, in the iPhone simulator, and for small jobs. On an Apple M4,
600 frames of the forest in *Ocarina* take 64% fewer processor cycles and a scene of *Majora's Mask* 56% fewer, at about the same speed.
Six frames from each of 157 save states of both games were drawn both ways. *Ocarina* had at most 11 dots of a picture that differ, each by one step
of 255, and *Majora's Mask* none. A test compares both for 60 random ways to paint, in all colour and depth formats.
The programs that the game runs for each corner now take eight corners at once, with results equal to the last bit. With fewer
wake-ups of other cores, 600 frames of three scenes then took 15 to 26% fewer cycles.
Not measured: the battery's use on an iPhone, and the power that the graphics chip itself takes. Linux and Windows still use the processor.

## Performance bar

Two optional lines show the load of the emulated console and of the device. Waiting time is close on the
Game Boy Advance, where the emulator notices waiting loops. The other older consoles are looked at once per line of the picture. That reads
94 to 97% for *Harry Potter and the Chamber of Secrets*, which counts in memory while it waits.
On the 3DS an instruction counts as one clock, so its processor looks less busy than on the console. Tests cover the
numbers. The lines were seen in a window without a screen and in the iPhone simulator, which has no battery.
Not tried: the battery's use on a real iPhone, and Linux or Windows.

## Sound beside other apps on iPhone

Games ask iOS to mix their sound with that of other apps, and the library's music stays off while another app plays.
The simulator accepts this, but it does not let one app stop another even without the change, so it cannot show the
difference. Not tried: music or an audiobook from another app on a real iPhone.

## Save state menus

Synthetic tests cover the ten slots. On a Mac a program chose the menu commands in
the running player: saving to and loading from a slot, undo, pause, mute and
volume. Not tried: choosing them by hand, and the lists on a real iPhone.

## Known input gaps

Controls have synthetic tests for keyboard and gamepad mappings. No physical
gamepad has been tested, alone or as a pair, including its reported name for a controller section.

## Nintendo 3DS plan

Steps 1 to 4 are done, and the iPhone can play as well. *Ocarina of Time 3D* (USA,
revision 1) is the first test game. *Majora's Mask 3D* is the second. Only decrypted
cartridges are planned, so no keys or system files from a console are needed.

Games lean on the console's operating system for threads, memory, files and
sound, so Ectoplasm provides those calls itself.

1. **Start up.** Done. The cartridge, its memory, the processor, the system calls and the services.
2. **First picture.** Done. The graphics chip's commands and vertex programs, drawn on the processor at first. Apple devices
   now [draw on their graphics chip](#3ds-drawing-on-the-graphics-chip).
3. **Playable on the Mac.** Done, with rewind and sharing: both screens, touch by mouse, the circle pad and
   saves on disk. Save states work: *Ocarina* went through one at every step in the title, the
   house, a menu and the forest, and the machine stayed identical to a run without them.
4. **Sound.** Done: 24 voices, compressed samples, filters, and the echo that games add themselves.
5. **Majora's Mask 3D.** Playable through its opening and in Clock Town. Every other area opens too,
   but the story was not played further.
6. **iPhone.** Playable: both screens, touch, a circle pad, all buttons, sound and
   saves, tried by hand on an iPhone 16 Pro Max. A game that falls behind
   fades out briefly and does not crackle. Nothing in the way of speed
   needs translated code, which apps there normally cannot run. The phone got
   very hot within minutes at first. Now it takes longer to get warm and gets less warm. See [Planned](#planned).

Pictures a second over the first minute of *Ocarina of Time 3D*, measured before the graphics chip did the drawing.
The console shows 60.

| Device | Average | Slowest second | First 10 s | Last 10 s | Without dots |
|---|---|---|---|---|---|
| Mac, Apple M4 | 100 | 82 | 160 | 93 | 155 |
| iPhone 16 Pro Max | 78 | 61 | 134 | 67 | 135 |

On the iPhone 16 Pro Max the forest ran at about 45 of 60, less once the phone was warm, and the sound
broke up. The game itself draws 30 pictures a second there. Slow devices now leave out some of
them: on the Mac that raised the forest from 68 to 90. Only what goes straight to a screen is left out, since games
draw some things, such as the background of a menu, just once. In a simulation with the phone's speed the forest
then holds 59 to 60 without a break in the sound.

*Fire Emblem Fates* draws both screens in the same place, one after the other. Leaving out pictures compared only where they
start, and the lower screen starts a little further in, so on an iPhone it flickered between its own picture and the upper
one. Now whole areas count. Over 2,240 pictures from power-on, with every second one left out, the lower screen went back and
forth 737 times before and 35 times after, as it does with none left out (36). Each picture shown there, and in 1,608 of
*Ocarina of Time 3D*, was also in the run with none left out.

On an iPhone the sound of *Fates* also skips, reported by a player and not measured there. The sound itself is whole: 35 seconds
from power-on had no gap, step or clipping. The game is heavy. On an Apple M4 a picture took 8.9 ms on average from 900 to 1,460
with every second one left out, and about 60% of a busy stretch went into waiting for the graphics chip. A picture needs 6 to 10 rounds on the
chip, and each costs about 0.35 ms besides 0.16 of drawing. Watching for the end of a round instead of sleeping was slower (11.5 ms).
Next: measure it on the phone, and send fewer rounds.

Played by hand on the iPhone 16 Pro Max after that, *Ocarina* stayed at or close to full speed for most of the
time. It fell to about 50 of 60 for a second when entering a large area, and the sound broke up for two split seconds in the
opening. The phone got very hot within a few minutes and used its battery quickly. With drawing on the graphics chip it took
longer to get warm and was less warm, by the player's hand. Nobody measured it since.

Step 3 was meant to need the graphics hardware and translated game code. A
profile showed otherwise: game code takes a small part of the time, and most
went into drawing dots one by one. Textures are now unpacked once and kept,
hidden dots are dropped before their colour is worked out, vertex programs are
decoded once, and triangles are drawn in bands on all processor cores. That part
is in Blood, and its pictures are the same dot for dot as before. Linux and Windows still draw this way.

On an Apple M4 the title scene, tested on its first 900 pictures, went from about 53 to over 130 pictures a
second, and the forest outside Link's house runs at about 65. The console shows 60.
In the window the forest held 58. Larger places, such as Hyrule Field, are not tried.

*Ocarina of Time 3D* was played from a new file through the opening to Link's
house, saved there from the game's own menu, started again from that save in a
new run, and played on through the door, the talk with Saria and a short walk
in front of the house. No fight, dungeon or shop was tried, and nobody has
played it by hand for long.

After that, 101 of the 109 areas of *Ocarina* were each opened as young Link, by changing the
save in memory, and 14 as grown Link. All looked right. The other eight are test rooms that the
cartridge does not hold. A fight, a purchase, a dungeon's boss and the last scene worked too.

*Majora's Mask 3D* was played from a new file through the ride in the forest, the Lost Woods,
where Link runs, rolls and jumps, and the fall to his change into a Deku Scrub. Save states there
continue exactly. It needed the motion sensors, light worked out for every dot, an answer from the
console's keyboard and from infrared, and one interrupt for two fills at once. Its scenes hold about twice the dots of *Ocarina*. On an Apple M4 the scene with Skull Kid ran at 67
pictures a second, or about 100 with some left out. The Lost Woods ran at about 100. It was not tried on a phone.

After that, all 106 areas that its list of entrances names were each opened as Link by changing the
memory, and looked at: the towns, shops, temples and boss rooms. None stopped the emulator. Two are
test rooms. In Clock Town Link talked, walked and swam, and in Snowhead he fought with his sword.
In Ikana Canyon the sky is plain white. The game asks for that colour, but nobody compared it with a
real console. The story after the first scenes, the temples and the bosses were not played through.

*Fire Emblem Fates* (Special Edition, USA) goes through its first setup, the title and the main menu, and
a new game was played by script through making a character, the opening movie, the prologue and chapters 1 and 2, to the
first turn of chapter 3. Fights, level-ups, Dragon Veins and saving between chapters worked, and after a restart the game
went on from that save. Nobody has played it by hand. It needed
the list of files in a save, extra data, a second save on the memory card, which is kept in the same save file here,
and the chip that turns the colors of movies into dots. Movies that
are turned, or that use 16 bits a sample, are written but no game has used them here. The movie runs at full speed on an
Apple M4. The speed on an iPhone is not measured.

The game's own processor takes less work since instructions run in one loop. In processor cycles on an Apple M4, with
the same machine and picture afterwards:

| Scene | Before | After |
|---|---|---|
| *Fates*, opening movie | 16.1 G | 10.1 G |
| *Ocarina*, title | 6.9 G | 5.7 G |
| *Ocarina*, Link's house | 11.1 G | 9.0 G |
| *Majora's Mask* | 8.7 G | 6.1 G |

Rewind keeps what changed every half second. In four scenes of the three games all 21 steps back gave exactly the
earlier machine. Each step costs 2 to 2.6 ms while playing, 6.9 at most. A phone's memory use and speed with it are not measured.

Sharing sends the game's file in parts and squeezes the state. On one Mac, a second player copied a 343 MB game from the first in
6 seconds over the real network code, byte for byte, and went on from its state. *Fates*, 1.7 GB when packed, took 27 seconds.
A test covers a broken connection. Not tried: a real iPhone and two separate machines.

The console's keyboard is drawn over the lower screen. *Majora's Mask* took a name typed by touch and one from the
computer's keys, asked again after Cancel, and went on from a state in the middle of a word. It has only
the letters and signs of an American keyboard. A game that wants to check the text itself is not asked,
and suggestions, several lines and the filter for bad words are missing.

The processor was compared with Unicorn on 90,000
random instructions. One in 200 differs, always in floating point: the last
digit or the overflow of 64-bit numbers, or the sign of "not a number".

Known gaps in sound: the sound processor's own echo and delay, voices whose piece is
changed while it plays, surround sound, and the exact curve between samples. Other known gaps:
shadows and the console's own movement, which always lies still, geometry programs, procedural, cube and shadow textures, smaller
copies of textures, gas, the letters of the system, memory that is given back is
not used again, and clocks are counted as one for each instruction. The clock always starts at the same date.

The work follows public documentation such as
[3dbrew](https://www.3dbrew.org/wiki/Main_Page). Existing emulators are under the GPL and this
project under the MIT license, so their code is not copied.

## Planned

1. **Cooler 3DS games on the iPhone.** The phone still gets warm. The programs for corners and the game's own processor have
   become cheaper since it was last tried. The next step is to play for about ten minutes and read the performance lines.
2. **Rewind and sharing of 3DS games on a real iPhone.** Both work on a Mac. The phone's memory use, its speed with rewind, and
   sharing between two separate devices are not tried.
3. **More of Fire Emblem Fates**, by hand. Its first chapters showed no further gaps beside shadows on the ground.
4. **Shadows in 3DS games**, the one gap that *Fates* showed.
5. **Touch controls that can be moved** on the iPhone. An idea for later.

## Next milestones

1. Check the suite's remaining edge cases: the horizontal blank flag, the
   transfer count latch and serial registers.
2. Play later battles in The Third Age. Keep ROMs, personal saves and external reference binaries outside source control.
3. In 50-second runs of the sound
   queue with the frame rate up to 0.2% off, 17 to 56 ms of sound waited and
   none ran out. The delay inside the sound device and a sustained session in
   the player are still unmeasured. Verify the same input replay
   yields identical game state with host audio enabled or muted.
4. Exercise interrupted saves, focus changes and sustained play.
