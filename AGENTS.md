# Rules for agents in this repository

## Language

- Write everything in the repository in English: code, identifiers, commit messages, documentation and ADRs.
- Slovak exists only as a translation of the user interface (String Catalog `Localizable.xcstrings`).
- Write new UI texts in English. Add the Slovak translation at the same time.
- Write in the spirit of ASD-STE100 Simplified Technical English: short sentences, active voice, simple words, the same word for the same thing.

## Decisions (ADR)

- Record each architectural decision and each change of a decision as an ADR in `docs/adr/`.
- Use the template `docs/adr/0000-template.md`. Number the ADRs in sequence.
- Do not rewrite an accepted ADR. A new decision supersedes it (`Superseded by ADR-XXXX`).
- After each new ADR, update the table in `docs/adr/README.md`.

## Clean room

- Calmix is a clean-room implementation. Do not read, copy or translate code from eqMac, FineTune or Background Music (GPL).
- Apple documentation, Apple sample code and permissive (MIT, Apache-2.0, BSD) projects are allowed as references. Name the source in a comment.

## Audio thread

- Code that runs on the Core Audio IO thread must not allocate memory, take locks, call Swift `async` code, log or touch Objective-C objects.
- Settings go to the audio thread through preallocated snapshots and atomics. Data goes out through lock-free ring buffers.
- Create the IOProc block in a `nonisolated` function. A closure written inside a `@MainActor` method inherits the isolation, and Swift 6 traps on the IO thread.

## Privacy and secrets

- Calmix sends no telemetry. The only network request is the Sparkle update check.
- Never put signing identities, notarization passwords or the Sparkle private key in the repository.
- Keep local-only material in `local/`. Git ignores this folder.
