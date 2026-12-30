# Working on Ectoplasm

Ectoplasm is a standalone Game Boy Advance emulator for macOS, Linux and iPhone. Use
the Blood version in `package.blood` and the macOS developer tools, or Clang and SDL3 on Linux. Run commands from this checkout. The Blood
compiler repository is not part of the project.

## Where to work

- Keep emulated hardware in Blood under `src/`. Start with `machine.blood`
  for the bus, `cpu.blood` for instructions, and `timing.blood` for scheduling.
  Fix hardware behavior across cartridges. Avoid game-specific patches.
- Keep native window and sound code in `sdl/player.c`, for macOS and Linux. It
  has the functions that `src/player.blood` declares. The bar at the bottom of
  the window is in `native/bar.c` and the Mac menus are in `mac/menu.m`. The
  iPhone app has its own window and sound code in `ios/`, and links the emulator
  as a library through `src/library.blood`. The optional
  reference emulator is in `native/`. Normal builds and tests must work without mGBA.
- Preserve WASD for the D-pad, J/K for A/B, U/I for L/R and Return/Shift
  for Start/Select. Document input and CLI changes in docs/GUIDE.md.

## Verification

After checkout run `blood load .`. Add a focused regression test for behavior
changes using synthetic instructions or original cartridge data. For code
changes run the following checks and compare the two demo frames.

```sh
sh mac/sdl.sh # On a Mac, once.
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

CI checks a pull request on Linux first. If that passes and a file that the Apple
apps use changed, one Mac then checks both apps. Macs are scarce, so batch pushes.

For interactive changes run `./target/ectoplasm --play` and serve with J.
For compatibility fixes record the replay inputs, frame number and observed
result. Distinguish booting, reaching gameplay and verified save restoration.
Update ROADMAP.md when a milestone or known limitation changes.

## Data and delivery

Use disposable copies for save tests. Never overwrite a player's original
save. Do not make backups of a player's saves unless they ask. Look for saves only
before you delete or move something that may hold them. Keep external ROMs, BIOS
dumps, saves, captures and build output out of Git. Check the staged diff before
committing.

Use a topic branch and a pull request into `main`. Include checks run and
any remaining verification gaps. Keep the repository's PR restrictions intact.
Agents may merge a pull request without asking for further approval once it
is ready to merge and all applicable checks have passed on the latest commit.

## Leave the computer tidy

- Write nothing to Downloads, the Desktop or the home folder. Games there are the player's: read them, but run
  copies, since saves and states appear next to the file that is opened.
- Keep worktrees, builds, copies and logs in one folder per task, in your session's scratch folder or `target/`.
- Copy cartridges with `cp -c` on a Mac, which takes no extra space, and delete copies, states and logs after each check.
- Use one iPhone simulator. Shut it down afterwards, and delete any that you created.
- When a pull request is merged, remove its worktree with `git worktree remove` and delete the task's folder.
  Never remove a worktree with uncommitted or unmerged work, or what another session made, without asking.
- Before you delete anything outside your own folders, show the player what it is and how large, and wait for a yes.
- Before you finish, look at `git worktree list` and the size of your folders, and say what you left behind.

## Releases

Every merge that changes the app publishes a release from
`.github/workflows/release.yml`, one higher in the last place. Installed copies
download it by themselves (`mac/update.sh`), so `main` must always be fit to
play. For a bigger step raise the version in `mac/Info.plist`.

## Blood updates

`.github/workflows/blood.yml` looks for a new Blood release once a day and opens
a pull request. Without a `BLOOD_TOKEN` secret someone must approve its checks
there first. If all of `check.yml` passes it merges itself. If not, fix the
code on that branch. `retry.yml` repeats runs that never got a machine. To move by hand run `sh .github/blood.sh X.Y.Z`.
