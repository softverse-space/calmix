# Product Definition — Calmix

> Status: v0.2 · 2026-11-26 · Decisions: [ADR index](adr/README.md)
> Sources: [01 Market & eqMac analysis](research/01-market-and-eqmac-analysis.md) · [02 Technical architecture](research/02-technical-architecture.md) · [Design direction](design/design-direction.md) · [Mockup](design/mockup.html)

## 1. Summary

Calmix is a free, open-source macOS menu-bar app. It gives you a system-wide parametric equalizer, a per-app volume mixer and a live spectrum view.

It is **call-safe**: it never changes your output device, it never touches the microphone, and it stays out of Teams, Zoom and FaceTime calls.

## 2. Problem

- eqMac puts the parametric EQ, the spectrum analyzer and the per-app mixer behind a paid Pro plan.
- eqMac uses a virtual audio driver. During Microsoft Teams calls and screen share, audio can break (issues #976, #887, #862, #863). The user must switch eqMac off before calls.
- Driver-based tools often break after macOS updates, after sleep/wake and with Bluetooth headsets.
- Free alternatives (e.g. FineTune) have no parametric EQ and no spectrum view. They can also make calls very quiet.

## 3. Target user

- A Mac user who listens to music on headphones or speakers and wants a better sound.
- The same user takes Teams/Zoom calls every day and must not lose audio in a call.
- The user wants one click from the menu bar, not a big window.

## 4. Goals and non-goals

### Goals (v1)

1. Free parametric EQ with an interactive curve and a live spectrum.
2. Per-app volume and mute for every app that plays audio.
3. Zero call problems: Teams/Zoom/FaceTime work the same with the app on or off.
4. No driver, no installer, no admin password.
5. Beautiful, native macOS popover (see design direction).
6. Open source on public GitHub, Apache-2.0 license (ADR-0007).
7. Each output device has its own EQ preset (ADR-0006).

### Non-goals (v1)

- Microphone processing (noise removal, mic EQ).
- Spatial audio, 3D effects, "volume boost" above 0 dBFS.
- Per-app EQ (one global EQ only).
- Mac App Store release.
- Windows/Linux/iOS.

## 5. Product principles

1. **Do no harm.** If the app quits or crashes, sound continues normally.
2. **Calls first.** When a call starts, the app steps aside automatically.
3. **The graph is the editor.** Edit the sound directly on the curve.
4. **Quiet UI, loud signal.** The only colour on screen comes from the audio.
5. **Simple by default, powerful on demand.** Simple mode first, Advanced mode one click away.

## 6. Scope — features

Priority: **P0** = MVP, **P1** = v1.0, **P2** = later.

| # | Feature | Priority | Notes |
|---|---------|----------|-------|
| F1 | Menu-bar icon, click opens popover | P0 | 3 icon states: on, bypassed, call mode |
| F2 | Master on/off (bypass) | P0 | Also on right-click of the icon and a global shortcut |
| F3 | Advanced EQ: up to 16 bands, drag nodes on the curve | P0 | Low cut, low shelf, bell, high shelf, high cut; scroll = width (ADR-0005) |
| F4 | Band inspector (Freq, Gain, Q, type) | P0 | Type values, arrow keys nudge |
| F5 | Live spectrum behind the curve | P0 | 60 fps, paused when popover is closed |
| F6 | Preamp + automatic headroom + soft limiter | P0 | Prevents clipping |
| F7 | Call safety: exclude call apps + auto-bypass during calls | P0 | See section 8 |
| F8 | Per-app mixer: volume, mute, peak meter | P0 | Only apps that play audio now |
| F9 | Presets: built-in + save/rename/delete | P1 | JSON files |
| F10 | Simple mode: 10-band graphic EQ + quick presets | P1 | Bass+, Vocal, Treble+, Flat |
| F11 | Preset per output device | P0 | Auto-switch when macOS output changes (ADR-0006) |
| F12 | AutoEQ import (`ParametricEQ.txt`) | P1 | Headphone correction |
| F13 | Launch at login | P1 | `SMAppService` |
| F14 | Auto-updates (Sparkle) + Homebrew cask | P1 | |
| F15 | Settings: excluded apps, devices, shortcut, appearance | P1 | Excluded apps also from mixer right-click (ADR-0004) |
| F16 | Balance (L/R) | P2 | |
| F17 | Per-app volume above 100 % | P2 | Decided: not in v1 |
| F18 | Localization (SK, others) | P2 | English first |

## 7. Key user flows

1. **First run:** user opens the app → short onboarding → macOS asks for "System Audio Recording" permission → EQ starts flat.
2. **Tune sound:** click icon → drag a node on the curve → hear the change at once → save as preset.
3. **Mix apps:** click icon → lower Safari, mute Slack → close popover.
4. **Call:** Teams call starts → app bypasses the EQ automatically → icon shows call state → call ends → EQ comes back.
5. **Output change:** user selects "Realtek USB2.0 Audio" in the macOS Sound menu → Calmix loads the "Edifier" preset and shows a toast. Back to MacBook speakers → the speaker preset loads.
6. **Problem:** user clicks "Bypass" → all audio goes straight to the device at once.

## 8. Call safety — requirements

The app must:

1. Never change the system default input or output device.
2. Never install a driver and never create a public audio device.
3. Never open or process the microphone.
4. Exclude call apps from processing by bundle ID (Teams, Zoom, FaceTime, Webex, Slack). The user edits the list in Settings and in the mixer right-click menu.
5. Bypass all processing while any input device is active or a Bluetooth headset is in headset (HFP) mode. Show the call-mode banner with "Keep EQ on".
6. Stay out of macOS call ducking.
7. Remove all taps within 100 ms on bypass, quit or crash recovery.

Acceptance test: a 30-minute Teams call with screen share and system audio, on built-in speakers, wired headphones and AirPods. Result must be the same as with the app off.

## 9. Technical approach (summary)

- **Swift 6 + SwiftUI**, `NSStatusItem` + panel host. Minimum **macOS 26** (ADR-0010).
- **Capture:** Core Audio process taps (`CATapDescription`, `AudioHardwareCreateProcessTap`, `.mutedWhenTapped`) into a private aggregate device. The real output device is the main sub-device. No virtual driver.
- **DSP chain (audio thread):** per-app gain → mix → EQ (own RBJ biquad cascade, `vDSP_biquadm` as option) → preamp → soft limiter → output.
- **Real-time rules:** no allocation, no locks, no Swift async on the audio thread. Settings go in through atomic snapshots. Spectrum data goes out through a lock-free ring buffer.
- **Spectrum:** Accelerate FFT, Hann window, log-frequency bins, smoothing, SwiftUI `Canvas`.
- **Storage:** presets and settings as JSON in Application Support.
- **Distribution:** Developer ID signing + notarization, GitHub Releases, Sparkle 2, Homebrew cask later.
- **License:** Apache-2.0 + NOTICE for name and icon. Clean-room: we do not read eqMac, FineTune or Background Music code (GPL).
- **Build:** XcodeGen `project.yml` + local package `CalmixCore` for testable logic (ADR-0008).
- **Releases:** local `release.sh` (Developer ID, notarization, DMG) + Sparkle 2 appcast on GitHub Pages (ADR-0009).

Details: [02-technical-architecture.md](research/02-technical-architecture.md).

## 10. Non-functional requirements

| Area | Target |
|------|--------|
| Added latency | ≤ 20 ms (to confirm in spike 1) |
| CPU, popover closed | < 2 % of one core on Apple Silicon |
| CPU, popover open with spectrum | < 6 % |
| Memory | < 80 MB |
| Stability | 8 h playback with sleep/wake and device changes, no silence, no crash |
| Recovery | A dead tap (silence) is detected and rebuilt in < 2 s |
| Accessibility | VoiceOver for all controls, full keyboard use, Reduce Motion/Transparency |

## 11. Success metrics

- The owner uses it daily and does not switch it off for calls (primary).
- 0 open "call broken" bugs at v1.0.
- GitHub: 500 stars in 6 months (secondary).

## 12. Risks

| Risk | Mitigation |
|------|-----------|
| Tap returns silence after long uptime | Watchdog rebuilds the tap |
| No API to check the audio permission | Detect silence + clear onboarding screen |
| Bluetooth A2DP↔HFP switch, sample-rate change, sleep/wake | Rebuild the graph on every device event |
| Call apps still ducked or echo cancellation affected | Spike 2 with real calls before building UI |
| Taps quieter on multichannel devices | Measure in spike 1, compensate gain |
| AirPlay / TV outputs may not work as aggregate main device | Test in spike 3; fall back to bypass on that device |

## 13. Roadmap

| Phase | Content | Exit criterion |
|-------|---------|----------------|
| 0 — Spikes | 1: tap passthrough + latency · 2: Teams/Zoom coexistence · 3: Bluetooth + 4 h run · 4: spectrum CPU | All 4 pass, or the architecture changes |
| 1 — MVP | F1–F8, F11 | Owner uses it daily for 1 week |
| 2 — v1.0 | F9, F10, F12–F15, signed DMG, Sparkle, website | Public release on GitHub |
| 3 — Later | F16–F18, community requests | — |

## 14. Name

**Calmix** (ADR-0002). Before the public release: USPTO/EUIPO class 9 check, reserve domain, GitHub repo and cask name.

## 15. Decisions log

| Topic | Decision | ADR |
|-------|----------|-----|
| Name | Calmix | 0002 |
| Signing | Developer ID (owner has the account) + Sparkle | 0009 |
| EQ bands | Simple 10, Advanced up to 16 | 0005 |
| Excluded apps | Settings list and mixer right-click | 0004 |
| Device presets | P0, keyed by device UID | 0006 |
| Repository | Local git only, not on GitHub yet | — |
