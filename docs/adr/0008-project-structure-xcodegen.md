# ADR-0008: Project structure – XcodeGen and the CalmixCore package

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl

## Context

Mainly agents work on the app. Agents cannot easily read the `.xcodeproj` file, and changes to it cause conflicts. We want to test the DSP and the preset logic quickly from the terminal. The Minutes project uses the same structure with success.

## Decision

- XcodeGen generates the Xcode project from `apps/macos/project.yml`. The `.xcodeproj` is not in git.
- `apps/macos/CalmixCore` is a local Swift package without UI and without Core Audio devices: biquad math, EQ curve, presets, AutoEQ import, device-preset mapping. Tests: `swift test` (Swift Testing).
- `apps/macos/Calmix` contains the UI, the Core Audio engine and Sparkle.
- Swift 6 language mode, `SWIFT_STRICT_CONCURRENCY: complete`, Hardened Runtime on, no App Sandbox.
- Signing: ad-hoc by default (`Config/App.xcconfig`). A local `Config/Signing.xcconfig` (not in git) sets the Developer ID team.

## Consequences

- Build: `xcodegen generate && xcodebuild -scheme Calmix build`.
- With ad-hoc signing, macOS can ask for the System Audio Recording permission again after each build.
