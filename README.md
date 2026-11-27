# Calmix

A free, open-source equalizer and app mixer for the macOS menu bar. It is call-safe.

Website: <https://softverse-space.github.io/calmix/>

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
