# ![Ectoplasm](assets/spirit-valley.png)

> “That is not dead which can eternal lie,<br>
> And with strange aeons even death may die.”
>
> — H. P. Lovecraft, [*The Nameless City*](https://www.hplovecraft.com/writings/texts/fiction/nc.aspx)

Ectoplasm is a multi-system emulator for macOS, Linux, and iPhone written in [Blood](https://github.com/anomalyco/blood).

## Support

All three apps open the formats below. Compatibility reflects tests of the shared emulator core. Individual games may vary by OS.

| System | Cartridge formats | Compatibility |
| --- | --- | --- |
| 8-bit handheld | `.gb` | Test ROMs checked. Commercial games untested |
| 8-bit color handheld | `.gbc` | Test ROMs checked. Commercial games untested |
| 32-bit handheld | `.gba` | Playable |
| Dual-screen handheld | `.3ds`, `.cci`, `.cxi` | Experimental. Requires decrypted cartridges |
| 8-bit home console | `.nes` | Playable with select cartridge boards |
| 16-bit home console | `.sfc`, `.smc` | Playable for NTSC games without extra cartridge processors |

| Operating system | How to play |
| --- | --- |
| [macOS 15+](docs/GUIDE.md#install-on-a-mac) | Install the release on Apple silicon with the command below |
| [Linux](docs/GUIDE.md#linux) | Build from source with Clang, LLD, and SDL3 |
| [iOS 17+](docs/GUIDE.md#iphone) | Build the iPhone app in Xcode on a Mac |

## Install on macOS

```sh
curl -fsSL https://raw.githubusercontent.com/jklafka/ectoplasm/main/install.sh | sh
```

[Guide](docs/GUIDE.md) · [Architecture](architecture.md) · [Roadmap](ROADMAP.md)
