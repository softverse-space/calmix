# ADR-0013: Popover uses quiet custom controls and a debug snapshot renderer

- **Status:** Proposed
- **Date:** 2026-11-27
- **Decided by:** Henrich Neuschl

## Context

The owner compared the first build with the approved mockup (`docs/design/mockup.html`) and asked for the mockup look. The native SwiftUI segmented `Picker` fills the selected segment with the accent colour. The native `Menu` cannot show the mockup's pop-up label (fill, link icon, "— Edited", up/down chevron). The design direction says "colour is data": chrome stays monochrome.

Visual checks must not start the audio tap, because a second tap fights with the running instance (spike 2).

## Options

1. **Native controls only** – least code. The popover does not match the mockup: blue segments, different pop-up buttons, sliders without a meter.
2. **Quiet custom controls where the mockup needs them, native elsewhere** – the segmented controls, value boxes, Simple sliders and volume sliders are drawn in SwiftUI. Switches, text fields, popovers and menus stay native (`NSMenu` opens from a custom label).
3. **Full custom UI** – most control, but menus and switches would lose native behaviour.

## Decision

We select option 2.

- `QuietSegmentedControl`, `ValueBox`, `GraphicSlider` and `VolumeMeterSlider` are SwiftUI views with VoiceOver labels, values and adjustable actions, and keyboard support.
- `MenuButton` shows a SwiftUI label and opens a native `NSMenu`.
- Colour tokens come from the mockup and resolve from the SwiftUI colour scheme (`AdaptiveColor`).
- Debug builds accept `--render-snapshots <dir>`. The app then renders the popover with sample data (`PreviewState`) in light and dark, Advanced and Simple, plus the menu-bar icon states and the app icon, writes PNG files and quits. It runs before the single-instance check and never calls `model.start()`.

## Consequences

- Custom controls need their own accessibility and keyboard work. Each new control must get it too.
- The snapshot renderer uses `NSHostingView.cacheDisplay`. It does not show the `NSPopover` glass, and inactive-window switches render grey.
- `AppModel` gets an optional `previewState` and an injectable library URL. Normal runs do not use them.
