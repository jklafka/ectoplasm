# Install Ectoplasm

Choose your device below. The downloads include the emulator. You don't need
Blood, Xcode or a compiler. On the [latest release](https://github.com/jklafka/ectoplasm/releases/latest),
look under **Assets** for the filename shown here. If a download is missing,
that release doesn't include it. The **Source code** archives are for developers.

| Device | Download | Installation |
| --- | --- | --- |
| [Mac](#macos) with Apple silicon, macOS 15+ | [Ectoplasm.zip](https://github.com/jklafka/ectoplasm/releases/latest/download/Ectoplasm.zip) | Drag to Applications |
| [iPhone](#iphone) with iOS 17.4+ | [Ectoplasm.ipa](https://github.com/jklafka/ectoplasm/releases/latest/download/Ectoplasm.ipa) | Sign with AltStore Classic using a Mac or PC |
| [Windows](#windows) 10 or 11, x64 | [Ectoplasm-windows-x64.zip](https://github.com/jklafka/ectoplasm/releases/latest/download/Ectoplasm-windows-x64.zip) | Extract and open |
| [Linux](#linux) on Debian 13, amd64 | [ectoplasm-linux-amd64.deb](https://github.com/jklafka/ectoplasm/releases/latest/download/ectoplasm-linux-amd64.deb) | Open in a package installer |

## macOS

1. Open the ZIP and drag **Ectoplasm.app** to **Applications**.
2. Open **Ectoplasm**. The app has no Apple Developer ID signature. If macOS
   blocks it and you trust the download, go to **System Settings → Privacy &
   Security**, find Ectoplasm and select **Open Anyway**.

The Mac app checks for updates at launch and every few hours. The
[guide](docs/GUIDE.md#install-on-a-mac) also covers the Terminal installer and update settings.

## iPhone

The IPA is unsigned. Tapping it in Files alone won't install it. You'll need
an Apple Account and access to a Mac or Windows PC for signing and refreshes.

1. Set up AltStore Classic once using its [Mac](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos)
   or [Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows)
   instructions. Leave AltServer running and keep the phone connected.
2. On your iPhone, download **Ectoplasm.ipa** to Files.
3. In AltStore Classic, open **My Apps**, tap **+** and select the IPA.
   Once installed, open Ectoplasm from your Home Screen.

With a free account, [refresh the app](https://faq.altstore.io/altstore-classic/your-altstore)
every seven days. Use **Refresh All** while AltServer is reachable.
Back up **On My iPhone → Ectoplasm** in Files before removing the app.

## Windows

1. Right-click the ZIP and choose **Extract All**.
2. Open the extracted **Ectoplasm** folder and double-click **Ectoplasm.exe**.
   Keep both DLLs and **valley.bmp** beside it. The executable is unsigned.

This experimental build supports local play. Device pairing is unavailable.
To update, close the app and extract the new ZIP into a fresh folder.
Your library and saves live in `%LOCALAPPDATA%\Ectoplasm\games`.

## Linux

Open the downloaded package in your software installer and select **Install**.
It installs the SDL runtime as a dependency. If you don't have a graphical
installer, run this from the download folder instead.

```sh
sudo apt install ./ectoplasm-linux-amd64.deb
```

Launch **Ectoplasm** from the applications menu. Install newer packages the
same way. For other distributions, see [building on Linux](docs/GUIDE.md#linux).

## First game

On a computer, select **Built-in paddle game** and press **J** to serve.
Use **A** and **D** to move. To play your own cartridge, choose **Import
cartridge** on a computer or **Games** on iPhone. See the [player guide](docs/GUIDE.md)
for controls and saves.
