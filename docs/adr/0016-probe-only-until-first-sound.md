# ADR-0016: The permission probe runs only until the first sound

- **Status:** Accepted
- **Date:** 2026-11-27
- **Decided by:** Henrich Neuschl

## Context

ADR-0014 switches to a non-muting probe when the real graph gets no sound for 3 s while a tapped app has a running output, and shows "Calmix gets no sound" when the probe is also silent.

A live test showed false alarms. After a Teams call the graph starts again. Spotify keeps its output running while it is paused or buffering, but it plays only silence. After 3 s Calmix switched to the probe, showed the permission banner, and went back to the real graph when the music started. The watchdog rebuild (risk R1) during a pause led to the same sequence. The user saw the banner twice after one call.

A running output is not proof of sound. Only a tap that delivers sound proves that the permission is granted.

## Options

1. **Longer timeout for everyone** – fewer false alarms, but a user without the permission hears silence for longer at the first start.
2. **Probe until the first sound** – after any tap delivers sound, the permission is known. Silence after that means that apps play silence.
3. **Read the TCC state** – no public API for the audio capture permission.

## Decision

Option 2, with a memory across launches:

- When a tap (real or probe) delivers sound, Calmix marks the permission as confirmed for this run. After that, silence never starts the probe.
- Calmix also stores the confirmation in the user defaults (`audioCaptureConfirmed`). In a later run the probe still starts on silence (the user can revoke the permission), but it shows the banner only after 30 s of silence instead of 3 s.
- A first start without the confirmation keeps the 3 s timeout of ADR-0014.

## Consequences

- No false banner after calls or when music is paused.
- If the user revokes the permission while Calmix runs, tapped apps stay silent until Calmix restarts. macOS asks to quit the app after such a change, so the risk is small.
- In a later run with a revoked permission, the banner appears after 30 s. The probe does not mute, so the user hears the sound (without the EQ) during this time.
