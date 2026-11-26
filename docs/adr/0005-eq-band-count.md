# ADR-0005: EQ band count

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl

## Context

A 10-band graphic EQ (octave bands from 31 Hz to 16 kHz) is the common standard. AutoEQ headphone profiles usually use 10 filters. Professional parametric EQs allow 16–24 bands. The CPU cost of a biquad is very small, so the limit is about usability, not performance.

## Decision

- **Simple mode:** fixed 10-band graphic EQ (32 Hz – 16 kHz) and quick presets.
- **Advanced mode:** parametric EQ with up to **16 bands**. Filter types: low cut, low shelf, bell, high shelf, high cut.

## Consequences

- All AutoEQ profiles fit.
- The band strip in the UI must scroll or wrap for more than 10 bands.
- We can raise the limit later without a change of the preset format.
