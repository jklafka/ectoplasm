# How Ectoplasm works

**The game knows what a paddle is. The emulator knows how to subtract four from a register.**

When you press Left in Ectoplasm's built-in game, the paddle moves four pixels.
Who decided it should move four pixels? Where does the paddle live? How does
that change reach your monitor?

Following that one movement through the Game Boy Advance (GBA) implementation
explains most of the architecture. Along the way we'll see why a graphics bug
can start in a timer, how sound keeps playing while the CPU sleeps, and what
it takes to run a game backwards.

[The big picture](#the-big-picture) · [Follow a frame](#follow-a-frame) ·
[Timing](#keeping-time) · [Graphics](#building-a-picture) · [Audio](#making-sound) ·
[Saving and rewind](#saving-and-rewind) · [Other consoles](#other-consoles) ·
[Debugging](#debugging-a-game)

## The big picture

A cartridge contains a program compiled for a particular computer, along with
data such as pictures, maps and sound samples. A ROM file is a copy of the
cartridge's read-only contents. The program already contains the game loop,
physics and rules. Ectoplasm supplies the computer it expects to find.

We'll call the computer running Ectoplasm the **host** and the simulated
console the **guest**. There are two loops to keep in mind. The host polls
input and presents pictures. Inside that loop, the guest executes its own
program, often running thousands of instructions before the host sees a picture.

```mermaid
flowchart TD
    Desktop["Desktop · SDL3, menus and controls"] <--> Player["Shared player · player.blood"]
    Phone["iPhone · library.blood and ios/"] <--> Player
    Player <--> API["Console trait"]
    History["Save states and rewind"] <--> API
    API <--> GBA["GBA · Machine"]
    API <--> GB["Game Boy / Color · Gb"]
    API <--> NES["NES · Nes"]
    API <--> SNES["SNES · Snes"]
```

The central design decision is **where to put the boundary between a console
and its player**. Open [console.blood](src/console.blood). Its `Console` trait
is much like an interface in other languages. A simplified player looks like this.

```text
machine = Console.power_on(cartridge)
while window_is_open:
    buttons = read_controls()
    if machine.play(buttons) fails:
        report(machine.explain())
        break
    queue_audio(machine.sound())
    present(machine.picture())
```

Each call to `play` runs up to the next completed picture. The player can
ask for dimensions, clock rate, persistent storage and a description of the
machine's state. It never needs to decode an ARM instruction. Conversely, the
GBA can finish a frame without a window, a keyboard or an audio device.

| Where to look | What lives there |
| --- | --- |
| [main.blood](src/main.blood) | Command-line entry, interactive play, ROM export and headless execution |
| [player.blood](src/player.blood) and [controls.blood](src/controls.blood) | Cartridge selection, input mapping, pause, speed and presentation |
| [sdl/player.c](sdl/player.c), [native/bar.c](native/bar.c) and [mac/menu.m](mac/menu.m) | Desktop implementation of the player's window services, control bar and Mac menus |
| [library.blood](src/library.blood) and [ios/](ios/) | The iPhone app owns the main thread and starts the shared player through `gba_player_run` |
| [compare.blood](src/compare.blood) | A second way to drive the cores, using scripted inputs and optional GBA reference comparison |

## Follow a frame

### 1. Load a real program

Run `./target/ectoplasm --play` without a file and the player calls
[paddle()](src/paddle.blood). It builds a small GBA ROM from ARM machine
instructions. Exporting that ROM and loading it from disk exercises the same
game. The no-argument command without `--play` runs a separate graphics demo.

The GBA's [boot()](src/machine.blood) allocates memory, initializes hardware
and puts the cartridge start address, `0x08000000`, in register 15. A
**register** is a small storage location inside the processor. Register 15
is the program counter, which tells the CPU where to fetch instructions.

Boot starts at the cartridge entry point. Ectoplasm initializes values that
the console's firmware would normally leave behind. When games ask that
firmware for services, [bios.blood](src/bios.blood) implements the calls in
Blood. This avoids requiring a separate firmware image. It also means each
service's results, memory accesses and timing need their own implementation.

### 2. Execute the first instruction

The first word in the paddle ROM is `0xea00000d`. It's a branch. The CPU
jumps over a reusable rectangle drawing routine to reach the setup code.
The game selects a graphics mode, places the paddle at x = 100, enables a
display interrupt and puts the CPU to sleep until the display signals it.

The GBA core is an **interpreter**. In [machine.blood](src/machine.blood),
`step` reads an instruction at the program counter and selects the decoder
for the current mode. ARM instructions are 32 bits wide and Thumb instructions
are 16 bits wide. [cpu.blood](src/cpu.blood) implements operations such as
arithmetic, comparisons, branches and memory transfers.

Interpreting instructions makes it straightforward to inspect the machine
between operations. The cost is repeated decoding and dispatch. Even a simple
loop that fills a rectangle executes its store and branch instructions many
times.

### 3. Turn a key into a hardware read

Press **A on the keyboard** to move left. **J** is the GBA's A button and
serves the ball. That distinction matters when reading input traces.

1. The desktop reports the keys. The player separates commands such as pause
   from buttons intended for the cartridge. A held direction stays pressed
   across frames. Pause toggles once per press.
2. The GBA implementation of `play` calls `next_frame`. It clears the previous
   audio output and calls `keypad` with the new button bits.
3. `keypad` updates the guest's input register at `0x04000130`. GBA buttons
   are **active low**, so a pressed button reads as zero.
4. The paddle program reads that address, inverts the bits and tests Left.
   If pressed, it subtracts four from register 2. The new paddle x coordinate
   is 96. The game also clamps the position so the paddle stays on screen.

The emulator has no field named `paddle_x`. We know what register 2 means
because we can read the game's source. For an unfamiliar ROM, that same
register could hold anything.

### 4. Write pixels through the memory bus

How can the same CPU instruction read a button or fetch a value from RAM?
The **bus** routes accesses by address. Hardware controls appear at addresses
the CPU can read and write, a technique called *memory-mapped I/O*.

| GBA address | What the game finds there |
| --- | --- |
| `0x02000000` | Working RAM for program data |
| `0x04000000` | Display control register |
| `0x04000130` | Keypad state |
| `0x05000000` | Color palettes |
| `0x06000000` | Video RAM (VRAM) |
| `0x07000000` | Sprite attributes |
| `0x08000000` | Start of cartridge ROM |

These are examples from the address space. [machine.blood](src/machine.blood)
and [bus.blood](src/bus.blood) handle address translation and the rules for
what a program can observe. A write can start a timer or trigger a transfer.
Some register bits always read as zero. Some reads even return data left on
the bus by an earlier operation. A byte array alone can't express those rules.

The paddle game erases the old rectangles and draws new ones. It uses GBA
mode 3, where each pixel occupies two bytes and each row is 240 pixels wide.
Its rectangle routine computes the first address like this.

```text
address = 0x06000000 + 2 × (y × 240 + x)
```

At x = 96 and y = 144, the first pixel is eight bytes earlier than it was at
x = 100. The program writes 40 colored pixels across each of four rows. The
CPU has now changed video memory. The display hardware still has to read it.

## Keeping time

The CPU can sleep while the display continues to draw. This is the central
scheduling problem. The physical devices operate concurrently, and a game
can observe which one finished first.

The GBA core uses a shared counter, `m.ticks`, measured in emulated clock
cycles. The numbers below come from [console.blood](src/console.blood),
[machine.blood](src/machine.blood) and [events.blood](src/events.blood).

| Interval | GBA clocks |
| --- | ---: |
| One second | 16,777,216 |
| One horizontal line | 1,232 |
| One full frame, 228 lines | 280,896 |
| One stereo sample from the mixer | 512 |

That gives about 59.73 frames per second. Only the first 160 lines carry a
visible picture. The interval after visible drawing is called **vertical
blank** (VBlank). Games often use it to prepare the next picture.

```text
Line 0                  Line 159     Line 160                  Line 0
|------ visible drawing -------|------ vertical blank ... ------|
                               ↑
                  publish picture, signal game
```

In `run`, the scheduler finds the next deadline, such as a display event,
timer expiration, audio sample or the end of the requested time budget.
It lets the CPU make progress up to that boundary, then services due events.
An operation can still have clocks left when the budget runs out. Keeping
that remainder lets the caller stop and resume without making the CPU faster.

Three details make the ordering matter.

- **Memory costs time.** [timing.blood](src/timing.blood) accounts for the
  memory region, access width and whether reads are consecutive. A branch
  can disrupt a run of fast cartridge reads.
- **Devices can move data.** Direct memory access (DMA) lets a game configure
  a transfer and have hardware perform it at a chosen event. That transfer
  uses bus time and can change what the next line displays.
- **Devices can signal the CPU.** An interrupt request records that something
  happened. Whether and when the CPU runs a handler depends on its settings.
  The paddle game uses the VBlank request to wake up, does its work and
  acknowledges the request before sleeping again.

The player has a separate concern, **wall time**. It has to deliver pictures
and audio at a comfortable rate on the host. During fast forward it can run
several guest frames before presenting one. The guest still sees the same
number of clocks per line. Changing that number to speed up play would also
change the game's relationship to its hardware.

## Building a picture

A **scanline** is one horizontal row of pixels. At clock 1,008 of each
visible line, `display_event` calls [scanline()](src/video.blood) before
transfers scheduled for horizontal blank (HBlank), the gap between rows.

Why build the picture a row at a time? Imagine a game that leaves a scoreboard
fixed at the top and scrolls the landscape below it. It can change the scroll
register partway down the screen. Rendering the whole scene from the final
register values would move the scoreboard too. Capturing each row preserves
changes between lines. It also sets a limit on accuracy for changes within a
single row.

The paddle's bitmap is the simplest case. A tiled scene uses several more
levels of indirection. Imagine a road with a car on it.

1. A **tile** stores a small reusable image, such as a patch of road. A
   **tile map** says which tile belongs at each location in the background.
   Scrolling changes which part of the map the display samples.
2. A tile pixel can be an index into a **palette**, a table of colors.
   Changing one palette entry can recolor every patch of road that uses it.
3. A **sprite** is an independently positioned image. The game can move the
   car by updating its coordinates in object attribute memory (OAM). The road
   underneath stays intact.
4. The renderer resolves which layers are visible at each pixel. Priority
   decides what is in front. Windows restrict where layers appear.
   [effects.blood](src/effects.blood) handles effects such as blending.

The core writes rows into `m.drawing`. At the start of line 160 it swaps
`m.drawing` and `m.screen`. This is **double buffering**. The player can read
a complete picture while the core has a separate buffer for the next one.
[paint()](src/console.blood) expands five bits per color channel to eight
for output. The desktop presents the result through SDL.

That swap explains a subtle point in the paddle example. The VBlank that
wakes the game has already published a picture. The new paddle position
appears in the following picture. The first call after boot is also shorter
than a full frame because the machine starts partway through the display cycle.

## Making sound

The GBA core mixes four tone channels with two queues of signed audio samples.
[tone.blood](src/tone.blood) models the tone generators.
[audio.blood](src/audio.blood) models the queues and stereo mixer.

A timer can tell a queue to advance to its next value. When the queue runs
low, DMA can refill it from memory. Independently, the mixer samples the
current channel values every 512 clocks, producing 32,768 stereo sample
pairs per emulated second. This can all happen while the CPU is asleep.

The player sends the resulting samples to the host in batches. Since a frame
lasts 280,896 clocks, it spans 548.625 sample intervals. Always producing
exactly 549 samples per frame would accumulate an error. Scheduling samples
against the continuous machine clock keeps the fractional remainder across
frames.

## Saving and rewind

There are three different answers to “where was I?”

| Mechanism | What it remembers | Who decides when |
| --- | --- | --- |
| Cartridge save | Bytes the game writes to persistent storage, such as a completed level | The game chooses what to save. The player flushes changed data. |
| Save state | A snapshot sufficient to resume the machine, even halfway through a jump | The player captures a point in execution. |
| Rewind | A bounded history of recent snapshots | The player samples the running machine periodically. |

[save.blood](src/save.blood) implements GBA cartridge storage behavior.
[slots.blood](src/slots.blood) manages save slots. For cross-device progress,
[moment.blood](src/moment.blood) tracks which devices' progress a copy
includes and [sync.blood](src/sync.blood) handles synchronization.

A screenshot would show where the ball is, but would it move up or down next?
A snapshot needs its velocity too. In the paddle program that means preserving
register 6. The same reasoning applies to pending interrupts, timer counters
and partially consumed audio queues.

In [state.blood](src/state.blood), each console visits its fields in a stable
order. One codec uses that list for both reading and writing. Disk states
identify the ROM and state version. The GBA leaves out the ROM itself and
temporary buffers it can regenerate. Changing the field layout requires
updating that console's state version.

[rewind.blood](src/rewind.blood) keeps the latest snapshot in full. For
earlier snapshots it records the old contents of changed 16-byte blocks.
Stepping back applies those changes and restores the machine. This saves
space when most memory stays the same. A game that rewrites large regions
frequently gets less history from the same memory budget.

## Other consoles

The shared interface ends at the picture, audio, controls, timing and state
operations. Each core chooses how to produce them.

| Core | Start reading here | An example of what differs |
| --- | --- | --- |
| Game Boy Advance | [machine.blood](src/machine.blood) | ARM and Thumb execution, timed transfers and scanline rendering |
| Game Boy and Game Boy Color | [gb.blood](src/gb.blood) | Their own [processor](src/gb_cpu.blood), [display](src/gb_video.blood) and [sound](src/gb_sound.blood) |
| NES | [nes.blood](src/nes.blood) | [Cartridge boards](src/nes_board.blood) can change which ROM bytes appear at a CPU address |
| Super Nintendo | [snes.blood](src/snes.blood) | A separate [sound processor](src/snes_spc.blood) and optional cartridge processors such as [Super FX](src/snes_fx.blood) |

The experimental Nintendo 3DS path has a separate entry in
[ctr_try.blood](src/ctr_try.blood). It deals with two displays, touch input,
[kernel services](src/ctr_kernel.blood) and a [programmable graphics
pipeline](src/ctr_gpu.blood). The shared player diagram above describes the
four `Console` implementations. See the [roadmap](ROADMAP.md) for the scope
of compatibility testing.

## Debugging a game

With a built executable, reproduce the paddle movement without opening a
window. The [guide](docs/GUIDE.md) covers setup and replay controls.

```sh
./target/ectoplasm --paddle-rom > target/paddle.gba
./target/ectoplasm --replay target/paddle.gba 2:- 1:ja > target/paddle.ppm
```

The replay runs two frames with no input, then one with J and A held together.
Standard output carries the final image. The diagnostic trace on standard
error gives a second view of the same moment.

| After frame 3 | Expected value | Meaning in this cartridge |
| --- | --- | --- |
| `r2` | `0x60` (96) | Paddle moved four pixels left |
| `r5` | `0x02` | Ball launched with horizontal velocity +2 |
| `r6` | `0xfffffffe` | Vertical velocity −2, moving up |
| Picture | Paddle starts at (96, 144) | The display picked up the new position |

Those observations help narrow a failure. If `r2` is still 100, check the
keypad read and the conditional subtraction. If `r2` is 96, inspect VRAM.
If the pixels are correct there, check when the row was captured and which
buffer the player presented.

The tests at the end of [paddle.blood](src/paddle.blood) go further by
checking a return, a miss and another serve. Smaller tests in
[bus_tests.blood](src/bus_tests.blood), [timing_tests.blood](src/timing_tests.blood)
and [picture_tests.blood](src/picture_tests.blood) isolate individual hardware
rules. For GBA work, `--diff-mgba` can compare frames against an optional
reference emulator. Normal builds and tests work without it.

When fixing a game, record the inputs, first failing frame and observed
result. Reduce the discrepancy to a hardware rule and test it with a small
program. A fix to that rule can help every cartridge that relies on it.
