# Working on Ectoplasm

Ectoplasm is a standalone Game Boy Advance emulator for macOS, Linux and iPhone. Use
Blood 0.0.19 and the macOS developer tools, or Clang and SDL3 on Linux. Run commands from this checkout. The Blood
compiler repository is not part of the project.

## Where to work

- Keep emulated hardware in Blood under `src/`. Start with `machine.blood`
  for the bus, `cpu.blood` for instructions, and `timing.blood` for scheduling.
  Fix hardware behavior across cartridges. Avoid game-specific patches.
- Keep native window and sound code in `mac/` for macOS and `sdl/` for Linux.
  Both have the functions that `src/player.blood` declares. The bar at the
  bottom of the window is in `native/bar.c`, which both use. `ios/host.m` has
  the same functions for the iPhone app, which links the emulator as a library
  through `src/library.blood` and shares `mac/sound.m` and `mac/gamepad.m`. The optional
  reference emulator is in `native/`. Normal builds and tests must work without mGBA.
- Preserve WASD for the D-pad, J/K for A/B, U/I for L/R and Return/Shift
  for Start/Select. Document input and CLI changes in docs/GUIDE.md.

## Verification

After checkout run `blood load .`. Add a focused regression test for behavior
changes using synthetic instructions or original cartridge data. For code
changes run the following checks and compare the two demo frames.

```sh
blood test
blood check
blood lint
mkdir -p target
blood build ectoplasm.main -o target/ectoplasm
./target/ectoplasm > target/frame.ppm
./target/ectoplasm --demo-rom > target/demo.gba
./target/ectoplasm target/demo.gba 4000000 > target/replay.ppm
cmp target/frame.ppm target/replay.ppm
```

For interactive changes run `./target/ectoplasm --play` and serve with J.
For compatibility fixes record the replay inputs, frame number and observed
result. Distinguish booting, reaching gameplay and verified save restoration.
Update ROADMAP.md when a milestone or known limitation changes.

## Data and delivery

Use disposable copies for save tests. Never overwrite a player's original
save. Keep external ROMs, BIOS dumps, saves, captures and build output out
of Git. Check the staged diff before committing.

Use a topic branch and a pull request into `main`. Include checks run and
any remaining verification gaps. Keep the repository's PR restrictions intact.

## Releases

Raise the version in `mac/Info.plist`, merge that, then push a tag such as
`v0.2` on `main`. `.github/workflows/release.yml` builds the Mac app and
publishes it. `install.sh` always takes the newest release.
