# Release

Calmix is signed with Developer ID, notarized and updated with Sparkle 2 (ADR-0009). The author makes releases on the author's Mac. No CI system has the keys.

## One-time setup

1. Copy `apps/macos/Config/Signing.xcconfig.example` to `Signing.xcconfig` and set `DEVELOPMENT_TEAM`.
2. Create the notarization profile. You enter the app-specific password yourself:
   `xcrun notarytool store-credentials calmix-notary --apple-id <apple-id> --team-id <TEAM_ID>`
3. Generate the Sparkle EdDSA key pair for Calmix. The private key stays in your Keychain:
   `apps/macos/build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys --account calmix`
4. Put the printed public key in `SPARKLE_PUBLIC_ED_KEY` in `apps/macos/project.yml`.
5. Back up the private key outside the repository:
   `generate_keys --account calmix -x <file>`
6. Publish the repository as `softverse-space/calmix` and enable GitHub Pages for `apps/site`. The feed URL is `https://softverse-space.github.io/calmix/appcast.xml`.

## Each release

1. Add the changes under `## Unreleased` in `apps/macos/CHANGELOG.md`.
2. Run `apps/macos/scripts/set-version.sh <X.Y.Z>`.
3. Run `apps/macos/scripts/release.sh`. It builds, signs, notarizes and staples `build/release/Calmix-<X.Y.Z>.dmg`.
4. Create the GitHub release `v<X.Y.Z>` with the `.dmg`.
5. Run `apps/macos/scripts/appcast.sh`. It signs the `.dmg` for Sparkle and adds the item to `apps/site/appcast.xml`.
6. Commit `apps/site/appcast.xml` and push.

`release.sh --skip-notarize` makes a signed local test build. Do not distribute it.
