# ![Ectoplasm](assets/spirit-valley.png)

> “That is not dead which can eternal lie,<br>
> And with strange aeons even death may die.”
>
> — H. P. Lovecraft, [*The Nameless City*](https://www.hplovecraft.com/writings/texts/fiction/nc.aspx)

Ectoplasm is a multi-system emulator for macOS, Windows, Linux, and iPhone written in [Blood](https://github.com/anomalyco/blood).

## Support

Compatibility reflects tests of the shared emulator core. Individual games may vary by OS.

| Console | Type | Cartridge formats | Compatibility |
| --- | --- | --- | --- |
| Game Boy | 8-bit handheld | `.gb` | Playable. One commercial game tested |
| Game Boy Color | 8-bit color handheld | `.gbc` | Playable. One commercial game tested |
| Game Boy Advance | 32-bit handheld | `.gba` | Playable |
| Nintendo 3DS | Dual-screen handheld | `.3ds`, `.cci`, `.cxi` | Experimental. Requires decrypted cartridges |
| NES | 8-bit home console | `.nes` | Playable with select cartridge boards |
| Super Nintendo (SNES) | 16-bit home console | `.sfc`, `.smc` | Playable for NTSC games without extra cartridge processors |

## Installation

**[Download and install Ectoplasm](installation.md)**. The packaged apps run without Blood.

| Operating system | How to play |
| --- | --- |
| [macOS 15+](installation.md#macos) | Drag the Apple silicon app to Applications |
| [Windows 10 or 11](installation.md#windows) | Extract the experimental x64 ZIP and open Ectoplasm.exe |
| [Linux](installation.md#linux) | Install the Debian 13 amd64 package or [build from source](docs/GUIDE.md#linux) |
| [iOS 17.4+](installation.md#iphone) | Sign the IPA with AltStore Classic or [build in Xcode](docs/GUIDE.md#iphone) |

[Guide](docs/GUIDE.md) · [Architecture](architecture.md) · [Roadmap](ROADMAP.md)
