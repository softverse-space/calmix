# Spike 1 – Process tap + aggregate passthrough

- **Date:** 2026-11-26
- **Code:** [`spikes/01-tap-passthrough`](../../spikes/01-tap-passthrough) (throwaway)
- **Machine:** Apple silicon, macOS 27.3, Xcode 27.2, Swift 6.4
- **Output device:** Realtek USB2.0 Audio (USB, 48 kHz, 0 input streams, 2 output streams)

## What the spike does

1. Creates a global stereo tap that excludes its own process. Mute behavior `.mutedWhenTapped`, private.
2. Creates a private aggregate device: the default output device is the main sub-device, the tap is a sub-tap.
3. Runs an IOProc on the HAL real-time thread: tap → optional low shelf (RBJ) and gain → output device.
4. Prints statistics every second: callbacks, all-zero callbacks, peak, delay between input and output time stamps.
5. `SIGUSR1` toggles bypass. `SIGINT`/`SIGTERM` tear down. A listener rebuilds the graph when the default output changes.

Run: `spikes/01-tap-passthrough/build-app.sh`, then `spikes/01-tap-passthrough/run.sh --buffer 128 --bass 9`.

## Results (automated runs on the dev Mac)

| # | Question | Result |
|---|----------|--------|
| 1 | Does tap → aggregate → device pass audio? | **Yes.** Tap format 48 kHz, 2 ch, Float32 interleaved (1 input buffer). Signal present, 0 all-zero callbacks. |
| 2 | Added latency (input → output time stamp) | **2 × buffer + 124 frames.** 512 frames: 23.9 ms. 256: 13.2 ms. **128: 7.9 ms.** No dropouts seen at 128. |
| 3 | Setup time | 240–270 ms. The first two runs took 3–4 s inside `AudioDeviceStart` (probably the first permission check). |
| 4 | Teardown time | ~130 ms (target was 100 ms). |
| 5 | EQ and gain in the IOProc | Works. +6 dB bass took the peak to −1.6 dBFS → auto preamp is necessary. |
| 6 | Bypass toggle (atomic flag) | Works without a glitch in the statistics. |
| 7 | Exclude apps by bundle ID | **Works on macOS 26+**: `CATapDescription.bundleIDs` is accepted and read back (`com.microsoft.teams2`, `us.zoom.xos`). Calmix requires macOS 26 (ADR-0010), so the app uses this API directly. |
| 8 | `kill -9` while running | The next start works at once. No device or tap is left behind. Audible check by the owner is still open. |
| 9 | Swift 6 on the IO thread | **Crash found and fixed.** A closure written inside a `@MainActor` method inherits main-actor isolation. Swift 6 then traps on the IO thread (`dispatch_assert_queue`). Create the IO block in a `nonisolated` function. |

## Owner test (2026-11-26)

- `--buffer 128 --bass 9`: the bass was clearly stronger. Peak reached **+2.7 dBFS** → digital clipping. The spike now has a soft clipper (linear to −1 dBFS, tanh knee to 0 dBFS).
- Ctrl+C in `run.sh` stopped only the log, not the spike. Fixed: `run.sh` now stops the spike too.

- Bypass by `SIGUSR1`: the bass went away. **Pass.**
- `kill -9`: music continued at once without EQ. **Pass.**
- Output switch in the macOS Sound menu while running: sound continued. **Pass.**
- Each new ad-hoc signed build makes the first `AudioDeviceCreateIOProcIDWithBlock` call wait 2–4 s (permission check for a new code signature). A stable Developer ID signature should remove this.

## Still open (needs the owner)

1. Switch to AirPlay outputs (Living Room, LG TV). Record the rebuild gap from the log.
3. Change the sample rate in Audio MIDI Setup (44.1 / 48 / 96 kHz).
4. A device with input streams (USB headset, AirPods): check that the mic indicator stays off. The spike switches off device input streams with `kAudioDevicePropertyIOProcStreamUsage`.
5. A second per-process tap in the same aggregate (per-app volume). Not built yet.
6. Spike 2: Teams call with the spike running and Teams excluded.

## Consequences for the app

- Default IO buffer: **128 frames** (≈ 8 ms). Use 256 or more for Bluetooth outputs.
- Auto preamp (headroom) is part of the MVP, not optional.
- Build the IO block outside any actor. `AGENTS.md` has the rule.
