# ADR-0011: Core Audio calls run on a worker queue, not on the main thread

- **Status:** Accepted
- **Date:** 2026-11-27
- **Decided by:** Henrich Neuschl

## Context

During spike 2, `coreaudiod` stopped answering. Every new Core Audio call then blocked in `mach_msg` without a timeout. The first Calmix build called Core Audio on the main thread and froze. A frozen menu-bar app cannot show the problem or let the user quit from the popover.

## Options

1. **Main thread** – simple. A hung `coreaudiod` freezes the UI.
2. **One serial worker queue** – an actor with a `DispatchSerialQueue` executor owns the tap graph and all property calls. The main actor only awaits results and keeps state.

## Decision

We select option 2.

- `AudioWorker` (actor, own serial queue) creates and destroys `TapGraph`, reads devices and processes, and installs listeners.
- `AudioController` (main actor) polls the worker every 250 ms and reconciles the wanted state one step at a time.
- When a worker call takes more than 4 s, the status becomes "macOS audio does not respond". The popover tells the user that sound plays without Calmix and how to restart `coreaudiod`.
- On quit, Calmix does not wait for the worker. macOS removes the private tap and aggregate device when the process ends.

## Consequences

- The UI stays responsive when `coreaudiod` hangs.
- State changes are asynchronous. The reconcile loop must run one at a time (`reconcileAgain` flag).
- Excluded bundle IDs only grow during a session, so new helper processes do not rebuild the graph again and again.
