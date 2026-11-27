# ADR-0015: Taps list process objects, not only bundle IDs

- **Status:** Accepted
- **Date:** 2026-11-27
- **Decided by:** Henrich Neuschl

## Context

ADR-0004 and ADR-0012 put apps into taps with `CATapDescription.bundleIDs`. A live test on macOS 26 showed that this does not work for every process:

| Tap description (Chrome plays a video) | Peak level |
|---|---|
| Mixdown, `bundleIDs = ["com.google.Chrome.helper"]` | 0.000 |
| Mixdown, `bundleIDs = ["com.google.Chrome"]` | 0.000 |
| Mixdown, process object of the helper PID | 0.569 |
| Global, exclude `bundleIDs = ["com.google.Chrome.helper"]` | 0.595 (not excluded) |
| Global, exclude the process object | 0.000 |
| Mixdown, process object + `bundleIDs` | 0.566 |

Chrome plays audio from "Google Chrome Helper (Aperitif)", a helper inside a framework. Two processes have the same bundle ID. The bundle ID does not match either of them. The mixer volume for Chrome had no effect, because the sound went through the global tap. The same risk applies to excluded call apps and their helpers.

## Options

1. **Bundle IDs only** – survives app restarts, but misses helper processes.
2. **Process objects only** – matches every live process, but a new process plays through the global tap until the graph is rebuilt.
3. **Process objects and bundle IDs** – the tap holds both. The test shows that Core Audio accepts the combination.

## Decision

Option 3. Each tap lists the process objects of every live process that matches the app (exact bundle ID or bundle ID prefix), plus the bundle IDs. The global tap excludes the same process objects. The audio controller compares the lists on each poll (250 ms) and rebuilds the graph when a matching process appears or ends.

## Consequences

- Per-app volume and mute work for apps that play through helpers (Chrome, Electron apps).
- Exclusion of call apps no longer depends on bundle ID matching.
- A new helper process plays through the global tap for up to one poll interval, then the graph rebuilds. A rebuild can cause a short click.
- Verify on each major macOS release that the combination still works (scratch test: one tap per variant, measure the peak).
