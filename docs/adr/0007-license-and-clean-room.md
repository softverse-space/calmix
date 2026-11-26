# ADR-0007: Apache-2.0 license and clean-room implementation

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl

## Context

Calmix is a public open-source project. eqMac (current releases), FineTune and Background Music are GPL. We want a permissive license and we want to protect the name and the icon.

## Decision

- License: **Apache License 2.0**, the same as the Minutes project. `NOTICE` says that the name "Calmix", the name "Softverse" and the icon are not licensed.
- Clean room: we do not read or copy code from GPL projects. Apple docs and permissive projects are allowed as references.

## Consequences

- Contributors must follow the clean-room rule in `AGENTS.md`.
- Apache-2.0 has an explicit patent grant. This is an advantage over MIT.
