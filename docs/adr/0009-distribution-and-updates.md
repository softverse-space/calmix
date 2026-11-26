# ADR-0009: Distribution – signed DMG, Sparkle updates, appcast on GitHub Pages

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl

## Context

Calmix is distributed outside the Mac App Store. macOS Gatekeeper blocks unsigned apps. An unsigned app can also lose the audio permission after each update. The owner has an Apple Developer account. The Minutes project uses the same release flow (Minutes ADR-0011, ADR-0021, ADR-0031).

## Decision

- Sign with **Developer ID Application**, notarize with `notarytool`, staple, and ship a `.dmg` as a GitHub release asset.
- Updates use **Sparkle 2** (Swift Package, exact version). The appcast is on GitHub Pages.
- Calmix has its own EdDSA key pair (`generate_keys --account calmix`). The private key stays in the author's Keychain and a backup outside the repository. The public key is in `project.yml`.
- The author makes releases locally with `scripts/release.sh` and `scripts/appcast.sh`. No CI system has the signing keys.
- The app asks before the first automatic check. Automatic install is off by default. Sparkle system profiling is off.
- The Debug build has no feed URL and never updates itself.
- Homebrew cask with `auto_updates true` comes later.

## Consequences

- Each release increases `CURRENT_PROJECT_VERSION`.
- We must test that an update keeps the System Audio Recording permission.
- A lost private key blocks updates until a key rotation.
