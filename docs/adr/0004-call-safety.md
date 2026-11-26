# ADR-0004: Call safety rules

- **Status:** Accepted
- **Date:** 2026-11-26
- **Decided by:** Henrich Neuschl

## Context

The main reason for Calmix is that the current tool breaks Teams calls. A call must work the same with Calmix on or off.

## Decision

- Calmix never changes the default input or output device and never opens the microphone.
- Calmix excludes call apps from all taps by bundle ID. Default list: Microsoft Teams, Zoom, FaceTime, Webex, Slack. Helper processes match their parent app.
- The user edits the list in two places: Settings → Excluded apps, and the right-click menu of a mixer row ("Exclude from processing").
- While an input device runs or a Bluetooth headset is in HFP mode, Calmix removes all taps (auto-bypass). The popover shows a call-mode banner with "Keep EQ on".
- Calmix keeps itself out of macOS call ducking.
- Bypass, quit and crash recovery remove all taps within 100 ms.

## Consequences

- During a call, the music EQ is off by default. The user can keep it on.
- Acceptance test: a 30-minute Teams call with screen share and system audio on built-in speakers, wired headphones and AirPods. Result must be the same as with Calmix off.
