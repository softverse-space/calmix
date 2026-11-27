# ADR-0014: Detect a missing audio permission with a non-muting probe

- **Status:** Accepted (amended by ADR-0016)
- **Date:** 2026-11-27
- **Decided by:** Henrich Neuschl

## Context

macOS has no public API to check or request the "System Audio Recording" permission. Without it, a tap gets only zeros. Calmix taps with `.mutedWhenTapped`, so the user would hear silence. An app that plays digital silence (a paused browser tab) also gives zeros, so silence alone does not prove a missing permission.

## Options

1. **Private TCC API** – exact. Not allowed (AGENTS.md, no private API).
2. **Show an error when the tap is silent** – simple. The user hears silence while the error shows.
3. **Probe** – when the real graph gets no sound for 3 s while a tapped app plays, replace it with a probe: the same global tap with `.unmuted`, and the IOProc writes silence. The apps play normally without the EQ. When the probe gets sound, go back to the real graph.

## Decision

We select option 3.

- If the probe also gets no sound for 3 s while an app plays, the status is `noPermission`. The popover tells the user to allow Calmix in System Settings → Privacy & Security → Screen & System Audio Recording and has an "Open Settings" button.
- The silence watchdog (risk R1) rebuilds only a graph that had sound before.

## Consequences

- The user never hears silence because of a missing permission. In the worst case, sound plays without the EQ.
- A paused tab can put Calmix into the probe for a while. When real sound starts, Calmix goes back to the real graph with a gap of about 100 ms of unprocessed sound.
- To verify: deny the permission in System Settings and check that music keeps playing and the banner shows.
