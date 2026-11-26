# ADR-0002: Product name Calmix

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl

## Context

The working name was "Simple Mac Equalizer". It is long, it is not distinctive, and "Mac" is an Apple trademark. Candidates and conflict checks are in [01-market-and-eqmac-analysis.md](../research/01-market-and-eqmac-analysis.md#4-naming).

## Options

1. **Calmix** – "calm" + "mix". Says reliable, call-safe and mixer. Short. No conflict found.
2. **Eqwell** – says "EQ" directly. Pronunciation is not clear.
3. **Equalia** – clear link to "equalizer". Longer.

## Decision

The name is **Calmix**.

- App file: `Calmix.app`. Bundle ID: `sk.softverse.Calmix`.
- Repository and Homebrew cask name: `calmix`.

## Consequences

- Before the public release, do a USPTO/EUIPO class 9 search and reserve the domain, the GitHub repository and the cask name.
- The local folder name "simple mac equalizer" does not change now.
