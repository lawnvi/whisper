<div align="center">

<img src="assets/app_icon_round.png" width="96" alt="Whisper icon">

# Whisper

Move text, files, clipboard, audio, keyboard/mouse input, and app windows directly between your own computers and phones.

[![Release](https://img.shields.io/github/v/release/lawnvi/whisper?include_prereleases&label=release)](https://github.com/lawnvi/whisper/releases)
[![Downloads](https://img.shields.io/github/downloads/lawnvi/whisper/total?label=downloads)](https://github.com/lawnvi/whisper/releases)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20macOS%20%7C%20Windows%20%7C%20Linux-lightgrey)
[![License](https://img.shields.io/badge/license-MIT-green)](./LICENSE)

[Website](https://whisper-lan.github.io/en) · [China mirror](https://whisper.127014.xyz/zh) · [Download](https://github.com/lawnvi/whisper/releases) · [User guide](docs/user-guide_en.md) · [Troubleshooting](docs/troubleshooting_en.md) · [中文](./README.md)

</div>

![Whisper file transfer](.github/image/file-share.png)

Whisper is a LAN collaboration app. Paired devices connect to each other directly over an encrypted channel: no server in between, no account, and it keeps working without internet. One device can stay connected to several computers and phones at once.

> This project is not related to OpenAI's Whisper speech recognition model.

## Features

| Feature | What it does |
| --- | --- |
| **Text and files** | Send text, files and whole folders like chat messages; transfers resume |
| **Remote files** | Browse, copy and edit the other device's files, or mount them as a disk |
| **Share links** | A browser download link for devices without Whisper |
| **Keyboard and mouse** | A software KVM: one keyboard and mouse across several computers |
| **Phone controller** | An Android phone as a touchpad, air mouse and keyboard |
| **System audio** | Play a computer's sound on one or more other devices; an Android phone can also be a computer's microphone |
| **Window flow** | Use a computer's windows or a phone's apps on another device |
| **Clipboard sync** | Copy on one device, paste on another |
| **Notifications** | Android notifications, such as verification codes, on your computer |

Also: quick send from the share sheet, a context menu or a hotkey, and desktop screenshots with markup.

Experimental: Web Transfer, which lets a device without Whisper exchange texts and files with this one in a browser (on phones only tried in Chrome on Android; not yet verified on an iPhone); receiving DLNA casts from video apps; waking a sleeping computer (it needs a cable, and has not been verified on real hardware yet).

<p align="center">
  <img src=".github/image/keyboard-share.png" width="49%" alt="Whisper keyboard and mouse sharing">
  <img src=".github/image/audio-share.png" width="49%" alt="Whisper audio sharing">
</p>

## Download

Get the installer for your platform from [Releases](https://github.com/lawnvi/whisper/releases); the [website](https://whisper-lan.github.io/en) picks the right file for your system.

| Platform | Requirement | Installer |
| --- | --- | --- |
| Android | 7.0 or later | `android-arm64-v8a.apk`, or `android-universal.apk` if unsure |
| macOS | 10.15 or later | Apple silicon `macos-arm64.dmg`, Intel `macos-x86_64.dmg` |
| Windows | 10 / 11, 64-bit | `windows-x86_64.exe` |
| Linux | x86_64 | `.deb`, `.rpm`, or `.AppImage` |

- The installers are not code-signed. If your system or antivirus blocks one, follow the steps in [Troubleshooting](docs/troubleshooting_en.md#it-wont-install-or-open).
- iOS / iPadOS is not on the App Store. Every release includes an unsigned `ios-unsigned.ipa` to sign and install yourself with a tool such as AltStore or Sideloadly; it has not been fully tested on a real device.

## Quick start

1. Install and open Whisper on two devices connected to the same local network.
2. Select the other device in the device list, then check and confirm the pairing code on both sides.
3. Open the conversation and start sending. Sound and keyboard/mouse sharing are at the top of the sidebar on desktop.

If the other device is not listed, select this device's name at the bottom left on desktop, or the plus button on a phone, then scan a QR code or enter the other device's IP address and port (`10002` by default).

Two shortcuts worth remembering:

| Action | Windows / Linux | macOS |
| --- | --- | --- |
| Send what is on the clipboard | `Ctrl+Alt+V` | `Cmd+Option+V` |
| Leave keyboard and mouse sharing | `Ctrl+Alt+Esc` | `Control+Option+Esc` |

The [user guide](docs/user-guide_en.md) covers every feature; for install, connection or stutter problems, see [Troubleshooting](docs/troubleshooting_en.md).

## Platform support

| Feature | Android | macOS | Windows | Linux |
| --- | :---: | :---: | :---: | :---: |
| Text and files | ✅ | ✅ | ✅ | ✅ |
| Sending folders | Receive only | ✅ | ✅ | ✅ |
| File browsing | ✅ | ✅ | ✅ | ✅ |
| Mounting | Can be mounted | ✅ | ✅ | Needs fuse3 |
| Share links | ✅ | ✅ | ✅ | ✅ |
| Keyboard and mouse | — | ✅ | ✅ | X11, GNOME, KDE Plasma |
| Phone controller | Controls | Controlled | Controlled | Controlled, as above |
| System audio | Playback only | ✅ | ✅ | ✅ |
| Phone as microphone | Sends | Receives | — | Receives |
| Window flow: view | ✅ | ✅ | ✅ | ✅ |
| Window flow: share | Android 10+ | ✅ | ✅ | GNOME 45+, KDE Plasma 6 |
| Clipboard sync | Text, in foreground | ✅ | ✅ | ✅ |
| Notifications | Sends | Receives | Receives | Receives |
| Screenshots | — | ✅ | ✅ | Varies by desktop |
| TV casting | — | ✅ | ✅ | ✅ |

On Linux, discovery depends on Avahi; video previews and TV casting need libmpv, and window flow needs FFmpeg 4 or later. Everything else works without them. For what each desktop needs on Wayland and how it asks for permission, see the user guide on [keyboard and mouse sharing](docs/user-guide_en.md#permissions-and-platform-limits) and [window flow](docs/user-guide_en.md#the-device-being-shown).

## Security

- Data between paired devices travels over a direct channel encrypted with X25519 and XChaCha20-Poly1305.
- LAN discovery and connection metadata are not encrypted, and neither are the local database or received files at rest.
- Devices only connect directly on the local network; there is no public relay. The implementation has not had an independent cryptographic audit.
- Keyboard and mouse sharing is meant for your own nearby devices, not for unattended remote control.

## Running from source

Report problems and ideas in an [issue](https://github.com/lawnvi/whisper/issues/new/choose). To run from source you need Flutter 3.44.9 (stable) and the toolchain for your target platform:

```bash
flutter pub get
flutter run
flutter analyze && flutter test
```

- On macOS, use `./script/build_and_run.sh`, which builds, signs, and launches the app.
- Linux also needs the development packages for Avahi, PulseAudio or PipeWire Pulse, GStreamer, libsecret, keybinder, jsoncpp, libmpv, libepoxy, and libpipewire-0.3.
- See [AGENTS.md](AGENTS.md) for code conventions, and the [documentation index](docs/README.md) for how each subsystem works (in Chinese).

## License

Whisper is open source under the [MIT License](./LICENSE): you may use, modify, and redistribute it, commercially too, as long as you keep the copyright and license notice. It is provided as is, without any warranty.

Third-party components shipped with it keep their own licenses. On the phone side, window flow uses the server from [scrcpy](https://github.com/Genymobile/scrcpy) (Apache License 2.0); see the [NOTICE](assets/window_stream/NOTICE.txt).
