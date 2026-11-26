# ADR-0003: Audio capture with Core Audio process taps, no driver

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl

## Context

eqMac and Background Music install a virtual audio driver and make it the default output device. This breaks Microsoft Teams calls (eqMac issues #976, #887, #862, #863), and it often breaks after macOS updates. Details: [02-technical-architecture.md](../research/02-technical-architecture.md).

## Options

1. **Virtual HAL driver (AudioServerPlugIn)** – works on old macOS. Needs an installer and admin rights. Changes the default device. Main cause of call problems.
2. **Core Audio process taps (macOS 14.2+)** – no driver. The tap mutes the original audio (`.mutedWhenTapped`) and a private aggregate device plays the processed audio on the real device. Needs the "System Audio Recording" permission.
3. **ScreenCaptureKit audio** – cannot mute the original audio. Usable only for visualization.

## Decision

We select option 2.

- A global tap captures all processes except Calmix, excluded apps and apps that have their own per-app tap.
- A per-app tap exists only when that app's volume is not 100 % or the app is muted.
- A private aggregate device uses the current real output device as the main sub-device. Calmix never changes the system default device.
- Minimum macOS: **15.0** (Swift `Atomic`, `AudioHardwareSystem` wrappers, fewer early tap bugs).

## Consequences

- No installer and no admin password.
- If Calmix quits or crashes, macOS removes the tap and audio plays normally.
- We must verify in spikes: added latency, tap silence after long uptime, Bluetooth A2DP/HFP switch, AirPlay outputs, sample-rate changes.
