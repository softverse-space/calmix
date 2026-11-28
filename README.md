<div align="center">

<img src="apps/site/images/icon-512.png" width="128" height="128" alt="Calmix app icon">

# Calmix

**Every sound on your Mac. Shaped by you.**

A system equalizer and app mixer in the macOS menu bar.<br>
Teams, Zoom and FaceTime calls stay untouched.

[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-1d1d1f?logo=apple&logoColor=white)](#requirements)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white)](apps/macos)
[![Release](https://img.shields.io/github/v/release/softverse-space/calmix?label=release&color=7b4dff)](https://github.com/softverse-space/calmix/releases/latest)
[![License](https://img.shields.io/badge/license-Apache--2.0-2f6feb)](LICENSE)

**[Download Calmix](https://github.com/softverse-space/calmix/releases/latest)** · [Website](https://softverse-space.github.io/calmix/) · [Build from source](#build-from-source) · [Changelog](apps/macos/CHANGELOG.md) · [Decisions (ADR)](docs/adr/README.md)

<img src="docs/images/readme-hero.png" width="860" alt="Calmix popover: Simple mode, Advanced mode with the band editor, and the EQ paused during a Teams call">

| Parametric EQ | Per-app volume | Call-safe | Private |
|---|---|---|---|
| Up to 16 bands on the curve, with a live spectrum. | Volume and mute for each app. | The EQ pauses during a call. | No telemetry. No driver. |

</div>

## What it does

- **Parametric EQ** with up to 16 bands. You edit the sound directly on the curve.
- **Live spectrum** behind the EQ curve.
- **Per-app volume and mute** for each app that plays audio.
- **Preset per output device.** Speakers, USB DAC and headphones each get their own EQ. Calmix switches the preset when macOS switches the output.
- **Call-safe.** No audio driver, no change of the default device, no microphone access. Teams, Zoom and FaceTime stay untouched, and the EQ steps aside during a call.
- **AutoEQ import** of a headphone correction (`ParametricEQ.txt`).
- **Automatic updates** with Sparkle.

## Requirements

- macOS 26 or later, Apple silicon or Intel.
- Permission "System Audio Recording" (macOS asks at the first start).

## Install

1. Download `Calmix-<version>.dmg` from the [latest release](https://github.com/softverse-space/calmix/releases/latest).
2. Drag Calmix to Applications and open it. The icon appears in the menu bar.
3. Allow "System Audio Recording Only" when macOS asks. You can change it later in System Settings → Privacy & Security → Screen & System Audio Recording.

Calmix checks for updates once a day. You can turn this off in Settings → General.

## Privacy

Calmix sends no telemetry and no audio. The only network request is the update check to the appcast on GitHub Pages. Calmix does not use the microphone.

## Build from source

You need Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
cd apps/macos
xcodegen generate
open Calmix.xcodeproj
```

The Debug build is signed ad hoc and does not update itself. See [Release](docs/release.md) for signed builds.

## Documentation

- [Product definition](docs/product-definition.md)
- [Market and eqMac analysis](docs/research/01-market-and-eqmac-analysis.md)
- [Technical architecture](docs/research/02-technical-architecture.md)
- [Design direction](docs/design/design-direction.md) and [mockup](docs/design/mockup.html)
- [Architecture decisions (ADR)](docs/adr/README.md)
- [Release](docs/release.md)

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
