# ADR-0006: Preset per output device

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl

## Context

The owner uses several outputs: MacBook speakers, Edifier speakers through a Realtek USB DAC, a BenQ monitor, AirPlay devices and headphones. Each output needs a different EQ.

## Decision

- Calmix stores a link from each output device to one preset. The key is the Core Audio device UID (`kAudioDevicePropertyDeviceUID`), not the name.
- When the macOS default output changes, Calmix rebuilds the audio graph on the new device and loads its linked preset. A toast shows the device and the preset.
- A device without a link uses the last global preset. The user links it with "Use for this device" in the preset menu.
- Settings → Devices lists known devices, their linked preset and an on/off switch.
- Calmix hides virtual devices (for example BlackHole and old eqMac devices) from this list by default.

## Consequences

- This feature is part of the MVP (P0).
- Some devices change the UID after a reconnect. We store the name and the transport type as a fallback match.
- AirPlay outputs must be tested in the spikes.
