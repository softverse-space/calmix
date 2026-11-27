# Calmix

A free, open-source equalizer and app mixer for the macOS menu bar. It is call-safe.

> Status: product definition. There is no app build yet.

## What it does

- **Parametric EQ** with up to 16 bands. You edit the sound directly on the curve.
- **Live spectrum** behind the EQ curve.
- **Per-app volume and mute** for each app that plays audio.
- **Preset per output device.** Speakers, USB DAC and headphones each get their own EQ. Calmix switches the preset when macOS switches the output.
- **Call-safe.** No audio driver, no change of the default device, no microphone access. Teams, Zoom and FaceTime stay untouched, and the EQ steps aside during a call.

## Requirements

- macOS 26 or later, Apple silicon or Intel.
- Permission "System Audio Recording" (macOS asks at the first start).

## Documentation

- [Product definition](docs/product-definition.md)
- [Market and eqMac analysis](docs/research/01-market-and-eqmac-analysis.md)
- [Technical architecture](docs/research/02-technical-architecture.md)
- [Design direction](docs/design/design-direction.md) and [mockup](docs/design/mockup.html)
- [Architecture decisions (ADR)](docs/adr/README.md)
- [Release](docs/release.md)

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
