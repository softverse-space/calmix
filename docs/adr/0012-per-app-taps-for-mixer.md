# ADR-0012: One process tap per app for the mixer

- **Status:** Accepted
- **Date:** 2026-11-27
- **Decided by:** Henrich Neuschl

## Context

The mixer needs a volume, a mute button and a level meter for each app (design direction, Mixer). One global tap gives only the sum of all apps.

## Options

1. **Per-app tap only when the volume is not 100 %** – fewer taps. No meter for most apps. A rebuild each time a slider leaves 100 %.
2. **A tap for each app that plays** – a meter for every app. A rebuild only when a new app (or a new helper process of an app) plays for the first time in the session.

## Decision

We select option 2.

- The private aggregate device has the global tap first, then one tap per app (`CATapDescription.bundleIDs` with the exact bundle IDs of the app and its helpers, `isProcessRestoreEnabled = true`, `.mutedWhenTapped`). Max 23 app taps.
- The global tap excludes the call apps and all apps that have their own tap.
- The IO thread mixes the taps with their gains (`volume²`, mute = 0), then applies the EQ.
- Excluded (call) apps get no tap. Their slider is disabled.

## Consequences

- Verified on macOS 27: Spotify plays through its own tap; the global tap is silent; 50 % volume lowers the level by 12 dB.
- A new app causes one rebuild (about 100 ms of unprocessed sound, no silence).
- The app list only grows during a session. Restart Calmix to forget old apps.
