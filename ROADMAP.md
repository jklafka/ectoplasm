# Ectoplasm compatibility roadmap

The [macOS player](README.md) runs external ROMs. These results describe
specific builds and checkpoints. Replays start with fresh cartridge storage.

## Consoles

Each console is written from scratch in Blood and plugs into the `Console`
trait in `src/console.blood`. The player, controls, save states, fast forward
and rewind are shared.

| Console | State |
|---|---|
| Game Boy Advance | Playable. See the checkpoints below. |
| NES (NTSC) | Playable. Boards 0–4, 7, 9–11, 34, 66 and 71. |
| SNES | Next. |
| Game Boy and Game Boy Color | After SNES. The tone channels can be shared. |

### NES results

The CPU matches all 8,991 lines of the `nestest` log, including cycle counts.
In the [NES test ROM collection](https://github.com/christopherpow/nes-test-roms)
all ROMs in `instr_test-v5`, `instr_misc`, `instr_timing`, `cpu_interrupts_v2`,
`ppu_vbl_nmi`, `apu_test` and `sprite_hit_tests` pass. Run one with
`--replay ROM 1700:-`. The result is printed after the registers.

Mega Man 2 (USA, board 1) reaches Wood Man's stage, where walking, jumping,
shooting and enemies work. The replay starts with
`600:- 4:t 120:- 4:t 200:- 4:t 200:- 4:d 30:- 4:t 700:-`.

### NES follow-ups

- `mmc3_test_2/4-scanline_timing` fails check 9. The line counter should run
  sooner on line 0 when the background uses the second tile set.
- `sprite_overflow_tests` 3 and 4 fail. The hardware's faulty overflow search
  is not copied.
- `dma_4016_read` fails. Sample playback can disturb a controller read on
  hardware. `ppu_open_bus` fails because unused bits never fade.
- Four board 11 demos in `other/` (`fceuxd`, `nestopia`, `nintendulator` and
  `test001`) show a grey screen. The cause is not known yet.
- Color emphasis bits, PAL timing, the second controller and the Zapper are missing.
- Boards 5 (MMC5), 19, 24, 26, 28 and 69 are the most useful ones to add next.
- Mega Man 2 is the only commercial game tested, headless. Sound has been
  measured, not compared with a recording.
- No battery save has been checked with a real NES game.

## Verified checkpoints

| Cartridge | Observed result |
|---|---|
| Built-in demo and paddle | Original image unchanged. Movement, serve, hit, miss, reset and frame stepping pass. |
| The Lord of the Rings: The Third Age (B3AE, revision 00) | Reached the first Basic Tutorial battle and selected Isildur. The game prompted for a movement destination. Later battles and EEPROM restoration remain unverified. |
| [2048-GBA](https://basil-termini.itch.io/2048-advance), revision 02 | The short replay reached score 8 and the longer replay reached 160. After saving with Start, a fresh machine restored the board with all 38,400 pixels matching. |
| [Skyland](https://github.com/evanbowman/skyland-gba/releases/tag/2022.1.7.0), 2022.1.7.0 | Menu rendered and responded to navigation. Gameplay and saves remain unverified. |
| [Goodboy Galaxy demo](https://goodboygalaxy.itch.io/goodboy-galaxy-demo), English Chapter Zero | Advanced through dialogue and moved right from the starting ship onto the platform section. The full game remains untested. |

The external [GBA tests](https://github.com/jsmolka/gba-tests/tree/a7113b67e63f83a9b321696ddd7042ccfad6c881)
for ARM, Thumb, SRAM, Flash64 and Flash128 each rendered the passing message
after 84,268,800 clocks. The five PPMs matched byte for byte. EEPROM has a
synthetic serial transfer test only.

### Reproduction notes

Use the [replay example](README.md#reproduce-a-game-session) for the score-8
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

The prefix ending just before the two S presses spans 3,252 frames. The
mGBA comparison found 1,720 differing frames and 1,247 differing pixels on
the final frame. The first difference was on frame 13.

## Differential results

Using the [documented reference build](README.md#compare-with-mgba), 25
frames without input matched exactly for the hello, shades, memory and BIOS
cartridges. Stripes differed on the first frame only. The ARM and Thumb ROMs
reported success in Blood, but their results differed from the reference
on 24 of 25 frames. The reference displayed ARM failure 522, a block store
with its base register in the list. Verify the behavior on hardware before
changing the CPU to match another emulator.

The same 715-frame sequence from the README was used for all three games.
The numbers include every mismatched frame, even when the screens later
agree. They are reproducible checkpoints, not compatibility scores.

| Cartridge | First differing frame | Differing frames | Different pixels on last frame |
|---|---:|---:|---:|
| 2048-GBA | 243 | 465 | 4,228 |
| Skyland | 16 | 280 | 27,155 |
| Goodboy Galaxy demo | 17 | 440 | 256 |

## Save states

Six Skyland checkpoints between frames 37 and 700 were saved and loaded into a
fresh machine. The next 60 frames matched the original in sound, and the whole
hardware state matched at the end. Flash and EEPROM games have only synthetic
coverage.

## Rewind cost

In 900 Skyland frames with input, 149 snapshots used 7.1 MB. The run took
2.50 seconds with rewind and 2.44 without. Fast forward has no sound yet.

## Known input gaps

Controls have synthetic tests for keyboard and gamepad mappings. No physical
gamepad has been tested, including its reported name for a controller section.

## Next milestones

1. Isolate the first color and timing divergences. Check against captured
   hardware behavior, especially pipeline refills, prefetch, interrupt arrival
   and the timing of DMA writes. Measure changes against these same replays.
2. Complete a battle and verify an isolated battery save round trip in
   The Third Age. Keep
   ROMs, personal saves and external reference binaries outside source control.
3. Extend bitmap sprite composition and affine mosaic. Add tests for windows
   crossing the screen edges and multiple overlapping translucent objects.
4. Compare the square, wave and noise channels with a reference recording.
   They have synthetic register tests only. Measure output latency,
   underruns and drift over a sustained session. Verify the same input replay
   yields identical game state with host audio enabled or muted.
5. Exercise EEPROM with a real game, interrupted saves, focus changes and
   sustained play. Profile before further optimization. A 715-frame headless
   2048 replay on the development Mac took about 1.19 seconds after adding
   scanline rendering. Reusing the scanline buffer cut measured allocations
   from about 114,500 to 72 with no measurable speedup.
