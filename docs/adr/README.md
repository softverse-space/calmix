# Architecture Decision Records

Each decision is a separate file. [ADR-0001](0001-record-decisions-in-adr.md) gives the rules. Template: [0000-template.md](0000-template.md).

| ADR | Title | Status |
|---|---|---|
| [0001](0001-record-decisions-in-adr.md) | We record decisions as ADRs | Accepted |
| [0002](0002-product-name-calmix.md) | Product name Calmix | Accepted |
| [0003](0003-capture-with-process-taps.md) | Audio capture with Core Audio process taps, no driver | Accepted, amended by 0010 |
| [0004](0004-call-safety.md) | Call safety rules | Accepted |
| [0005](0005-eq-band-count.md) | EQ band count | Accepted |
| [0006](0006-preset-per-output-device.md) | Preset per output device | Accepted |
| [0007](0007-license-and-clean-room.md) | Apache-2.0 license and clean-room implementation | Accepted |
| [0008](0008-project-structure-xcodegen.md) | Project structure – XcodeGen and the CalmixCore package | Accepted |
| [0009](0009-distribution-and-updates.md) | Distribution – signed DMG, Sparkle updates, appcast on GitHub Pages | Accepted |
| [0010](0010-minimum-macos-26.md) | Minimum macOS 26 | Accepted |
| [0011](0011-core-audio-off-main-thread.md) | Core Audio calls run on a worker queue, not on the main thread | Accepted |
| [0012](0012-per-app-taps-for-mixer.md) | One process tap per app for the mixer | Accepted |
| [0013](0013-popover-controls-and-snapshots.md) | Popover uses quiet custom controls and a debug snapshot renderer | Proposed |
| [0014](0014-permission-probe.md) | Detect a missing audio permission with a non-muting probe | Accepted |
| [0015](0015-taps-list-process-objects.md) | Taps list process objects, not only bundle IDs | Accepted |
| [0016](0016-probe-only-until-first-sound.md) | The permission probe runs only until the first sound | Accepted |
