# ADR-0010: Minimum macOS 26

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl
- **Amends:** [ADR-0003](0003-capture-with-process-taps.md) (minimum macOS 15.0)

## Context

ADR-0003 set macOS 15.0 as the minimum. Spike 1 showed that macOS 26 adds tap APIs that we need: `CATapDescription.bundleIDs` (exclude call apps by bundle ID) and `processRestoreEnabled` (keep a tapped app in the tap after it restarts). macOS 26 also has Liquid Glass for the popover. The owner does not want to support older systems.

## Options

1. **macOS 15** – more users. We must map bundle IDs to process objects, watch for app restarts and keep a second material for the popover.
2. **macOS 26** – less code and fewer test cases. Users on macOS 15 cannot use Calmix.

## Decision

We select option 2. Calmix requires **macOS 26** or later. The code has no `#available` checks for older systems.

## Consequences

- Deployment target `26.0` in `project.yml` and in the spikes.
- Exclusion of call apps uses `CATapDescription.bundleIDs`.
- The popover uses Liquid Glass only.
