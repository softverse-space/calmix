# Spike 2 – Call coexistence (Teams, Zoom, FaceTime)

- **Date:** 2026-11-26
- **Code:** [`spikes/01-tap-passthrough`](../../spikes/01-tap-passthrough) with `--call-apps --call-guard`

## What the spike adds

- `--call-apps` excludes call apps from the tap by bundle ID (`CATapDescription.bundleIDs`): Teams (new and classic), Zoom, FaceTime, Webex, Slack.
- A process monitor polls `kAudioHardwarePropertyProcessObjectList` every 250 ms. It logs each change of the processes that use audio input or output, with bundle ID and PID.
- `--call-guard` removes the tap while a process uses audio input. It rebuilds the tap after 2 s without input.

## Finding before the call test

macOS keeps audio input open all the time for system services: `com.apple.CoreSpeech` (Siri wake word) and `com.apple.MediaRemoteUIService`. A simple rule "any process uses input → bypass" bypasses all the time. The guard ignores these bundle ID prefixes: `com.apple.CoreSpeech`, `com.apple.corespeech`, `com.apple.MediaRemoteUIService`, `com.apple.siri`, `com.apple.assistant`, `com.apple.accessibility`.

## Test (owner)

1. Run `spikes/01-tap-passthrough/run.sh --buffer 128 --bass 6 --call-apps --call-guard` and play music.
2. Join a Teams test call (Settings → Devices → Make a test call), then a real call with screen share and "Include computer sound".
3. Repeat with built-in speakers, wired headphones, AirPods.
4. Check: Teams audio is clear, the other side hears you normally, no device prompt in Teams, music EQ comes back after the call.

## Results

Pending.
