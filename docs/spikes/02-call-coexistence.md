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

## Results (owner, 2026-11-26, 2 Teams calls)

Setup: `--buffer 128 --bass 6 --call-apps --call-guard`. Call 1 on MacBook Pro Speakers. Then the owner switched the output to Realtek USB2.0 Audio and made call 2.

| Time | Event |
|------|-------|
| 27.1 s | `com.microsoft.teams2.modulehost` starts audio output (join sound). |
| 28.9 s | `com.microsoft.teams2.helper` starts output. |
| 29.4 s | `com.microsoft.teams2.helper` starts input (mic). |
| 29.5 s | **Call guard on.** Tap removed in 139 ms. About 0.4 s after the mic started. |
| 61.9 s | Teams stops input (call ends). |
| 64.1 s | **Call guard off** after 2 s without input. Tap back in 115 ms. Owner: "the bass came back right after the call". |
| 72.7 s | Output changed to Realtek. Rebuild gap 1106 ms (aggregate creation on USB took 860 ms). |
| 84.9–116.4 s | Call 2: the guard switched on and off again in the same way. |

Findings:

1. **Teams audio comes from helper processes**, not from the main app: `com.microsoft.teams2.helper` (call audio, mic) and `com.microsoft.teams2.modulehost` (sounds, mic). The exclusion list must cover them.
2. Exact `bundleIDs` matching for helpers is not confirmed. **Decision for the app:** Calmix matches excluded apps by bundle ID prefix over the live process list (`com.microsoft.teams2` matches `com.microsoft.teams2.helper`) and puts each exact bundle ID it finds into the tap description. It updates the tap when a new matching process appears.
3. Between the first Teams output (27.1 s) and the guard (29.5 s), Teams sound could pass through the EQ if the helpers were not excluded. Finding 2 removes this risk.
4. The guard trigger "a non-system process uses input" works for Teams. Delay to bypass: about 0.4–0.5 s (250 ms poll + teardown).
5. The output switch rebuild takes up to 1.1 s on USB. The app should keep it shorter: create the new aggregate before it destroys the old one.
6. **Two spike instances at the same time hang** (a second instance did not exit). Calmix must be a single instance. Each instance's own output also appears as a process that the other global tap captures.

Still open: owner feedback on Teams call quality (clear audio, the other side hears normally, no device prompt in Teams), AirPods/HFP test, Zoom and FaceTime.

## Incident: coreaudiod stopped answering (2026-11-27, about 00:07)

- The owner's spike instance ran for about 35 minutes with `--call-guard`. It then ignored `SIGINT`.
- At 00:07–00:08 macOS logged crashes of `MediaRemoteUIService` (in an IOProc, `HeadTracker::UpdateCurrentPose`) and `avconferenced` (XPC timeout).
- After that, every new Core Audio client hung in `HALSystem::CheckOutInstance` → `HALC_ProxySystem` (`mach_msg` to `coreaudiod` without a reply). The first Calmix build hung in `AudioObjectAddPropertyListenerBlock` on the main thread.
- Recovery: `sudo killall coreaudiod`.
- The cause is not known. It can be the spike (frequent tap rebuilds) or a macOS problem.

Consequences for the app:
1. Never call Core Audio on the main thread without protection. A hung `coreaudiod` must not freeze the menu-bar UI. Move the graph and property calls to a dedicated serial queue and show "Audio system does not respond" after a timeout.
2. Log each tap rebuild with a counter, so that a long-run test can find a link between rebuilds and the hang.
