# 01 — Market and eqMac analysis

Research date: 2026-11-26. Sources: GitHub API (`gh`), vendor web pages, web search.
Items marked **(unverified)** come from a single secondary source or from general knowledge. Check them before you depend on them.

---

## 1. eqMac teardown

### 1.1 Status

| Item | Value | Source |
|---|---|---|
| Repo | `bitgapp/eqMac`, ~6.8k stars, 90 open issues | GitHub API |
| Latest release | v1.9.2 (2026-09-19). v1.9.0 / v1.9.1 in Sep 2026 | [releases](https://github.com/bitgapp/eqMac/releases) |
| Public source | **Only v1.3.2, without Pro features.** Newer releases come from a private fork. Last code-relevant commit in the public repo: Feb 2023. | [README notice](https://github.com/bitgapp/eqMac#readme) |
| Developer | Solo developer (Roman Kisil, @nodeful) | README, [#976](https://github.com/bitgapp/eqMac/issues/976) |
| Pricing (Pro) | $3/month or $30/year subscription; $40 lifetime for one Mac. Another search result says "$1/month" — **(unverified, prices differ between sources)** | [eqmac.app](https://eqmac.app/) |
| System req. | macOS 10.13+, Intel + Apple Silicon (site claim) | eqmac.app |

### 1.2 Free vs Pro

| Feature | Tier | Notes |
|---|---|---|
| System audio processing, volume booster, HDMI volume, balance | Free | |
| Basic EQ (Bass / Mids / Treble) | Free | 3 controls |
| Advanced EQ | Free | Fixed 10 bands, gain only |
| Expert EQ | **Pro** | Unlimited bands; per band: filter type, frequency, gain, bandwidth (Q or octaves). Filter type list is not published on the site **(unverified: likely peaking/shelf/pass)** |
| Headphone presets (AutoEQ, "4,600+ headphones") | Free for Advanced EQ, Pro for Expert EQ | Uses [AutoEq](https://github.com/jaakkopasanen/AutoEq) data |
| Super Presets (auto-switch preset per output device) | Free | Buggy: [#1022](https://github.com/bitgapp/eqMac/issues/1022) |
| Spectrum analyzer | **Pro** (part of Expert EQ) | |
| App Mixer (per-app volume) | **Pro** | |
| Spatial Audio (room simulation) | Pro | |
| Separate L/R EQ | Pro | |
| AudioUnit hosting ("Extra Effects") | Pro | |
| UI colors | Pro; feature visibility is Free | |
| Cloud sync, file rendering, virtual output, remote control | "Pro, in development" | |

**Conclusion:** Every feature the owner wants (parametric EQ, spectrum, per-app volume) is in Pro. Free gives only a fixed 10-band graphic EQ.

### 1.3 Architecture

Per the public README (v1.3.2 code) and release notes:

- **Native app** (Swift): audio processing, device management, window lifecycle, local API.
- **UI**: Angular + TypeScript web app, **hosted remotely** and cached offline. This allows over-the-air UI updates. It is shown in a web view inside the native app (not Electron). Consequence: the UI can break after a server or macOS change — see v1.8.13 "Fixed UI not loading for some users after macOS update".
- **Driver**: user-space **HAL Audio Server Plug-in**, based on Apple's Null Audio Server sample, written in Swift (credits: Pancake by Max Heim). The driver creates a pseudo device per real output ("AirPods (eqMac)", see [#904](https://github.com/bitgapp/eqMac/issues/904)). eqMac sets it as the system default output, reads the stream, processes it, and writes to the real device.
- **Helper**: privileged helper for driver install. **Removed in v1.9.1** because it broke on macOS 27 ([#1026](https://github.com/bitgapp/eqMac/issues/1026)).
- **New in v1.9.2 (Sep 2026)**: "Capture method per device (macOS 14.2+)" — a **"driverless" mode** that uses Core Audio process taps. The author recommends it as the fix for call-app problems ([#976](https://github.com/bitgapp/eqMac/issues/976), [#887](https://github.com/bitgapp/eqMac/issues/887)). User feedback on this mode is not available yet.

### 1.4 License

License history of `LICENSE` in the public repo (from git history):

| Date | License |
|---|---|
| 2017 | MIT (eqMac2) |
| 2020-04 | Apache-2.0 |
| 2021-05 | GPL-3.0 |
| 2021-07 → now | **Apache-2.0** |

So the current public code is **Apache-2.0, not GPL**. The closed Pro/1.9.x code has no open license.

Consequences for our clean-room project:

1. Do not copy code, assets, preset files, icons or UI from eqMac. The current app is closed source, so we cannot use it anyway.
2. Apache-2.0 would allow reuse with attribution and a NOTICE file. We still do not reuse it — we keep the project clean-room and independent.
3. "eqMac" is a product name. Do not use it in our name, icon or marketing. Comparison statements ("alternative to eqMac") are normally acceptable as nominative use **(not legal advice)**.
4. FineTune and MacMix are **GPL-3.0**. If we choose MIT/Apache, we must not copy code from them. Reading for ideas is legal, but for a clean-room claim, document that no code was copied.
5. AutoEq data (`jaakkopasanen/AutoEq`) is MIT **(verify before bundling)**.

### 1.5 Known issues (GitHub)

**Calls: Teams / Zoom / FaceTime / WhatsApp**

- [#976](https://github.com/bitgapp/eqMac/issues/976) — eqMac clashes with the Microsoft Teams virtual audio driver when you share the screen with sound. Result: no audio goes to the meeting. Comment from an Adobe user: "we run into this issue almost daily". The author: "solo dev project … no set timeline". Proposed fix: driverless mode in v1.9.2.
- [#887](https://github.com/bitgapp/eqMac/issues/887) — Volume controls stop working during and after a Teams meeting.
- [#863](https://github.com/bitgapp/eqMac/issues/863) — Microphone does not work with Voice Isolation in Teams.
- [#862](https://github.com/bitgapp/eqMac/issues/862) — FaceTime mic level is low while eqMac runs.
- [#605](https://github.com/bitgapp/eqMac/issues/605) — Mic volume very low in a CallKit call.
- [#647](https://github.com/bitgapp/eqMac/issues/647), [#965](https://github.com/bitgapp/eqMac/issues/965) — Zoom: no sound; Zoom slider mutes Zoom.
- [#648](https://github.com/bitgapp/eqMac/issues/648) — WhatsApp audio call crashes.
- [#934](https://github.com/bitgapp/eqMac/issues/934) — eqMac forces Chrome/Zoom to activate the microphone (fixed in 1.8.11 per release notes).

**Bluetooth / AirPods / device switching (HFP)**

- [#904](https://github.com/bitgapp/eqMac/issues/904) (19 comments) — AirPods cause a switch loop between "AirPods" and "AirPods (eqMac)". Audio interrupts.
- [#946](https://github.com/bitgapp/eqMac/issues/946) (51 comments) — Hangs, dropouts and stutter on BT headphones.
- [#1045](https://github.com/bitgapp/eqMac/issues/1045) — eqMac mutes itself when BT earphones connect; volume keys cannot unmute.
- [#1015](https://github.com/bitgapp/eqMac/issues/1015), [#1041](https://github.com/bitgapp/eqMac/issues/1041), [#957](https://github.com/bitgapp/eqMac/issues/957), [#933](https://github.com/bitgapp/eqMac/issues/933) — auto-select and reconnect problems.
- [#924](https://github.com/bitgapp/eqMac/issues/924) — Volume spikes for 1–2 s when the output device changes.
- Background **(general knowledge, unverified for eqMac specifically)**: when a call app opens a Bluetooth headset mic, macOS changes the headset from A2DP to HFP. The sample rate drops (16/24 kHz) and the device is re-created. A virtual-device app that does not follow this change produces silence, loops or distortion.

**Sample rate, latency, distortion**

- [#994](https://github.com/bitgapp/eqMac/issues/994) — Sound distorts after a few hours.
- [#1003](https://github.com/bitgapp/eqMac/issues/1003) — Crackling after macOS Tahoe 26.2.
- [#225](https://github.com/bitgapp/eqMac/issues/225) — Latency builds up over time; A/V sync lost.
- [#949](https://github.com/bitgapp/eqMac/issues/949), [#964](https://github.com/bitgapp/eqMac/issues/964) — Video latency.
- [#810](https://github.com/bitgapp/eqMac/issues/810) — Crackles on system notifications.
- [#847](https://github.com/bitgapp/eqMac/issues/847), [#1013](https://github.com/bitgapp/eqMac/issues/1013) — Wrong device / crash on sample-rate changes and high bit rates.

**Driver install**

- [#896](https://github.com/bitgapp/eqMac/issues/896) (27 comments) — Sonoma asks to install the driver at every start.
- [#854](https://github.com/bitgapp/eqMac/issues/854) — Cannot install drivers.
- [#1051](https://github.com/bitgapp/eqMac/issues/1051) (2026-11-18) — HAL driver killed with SIGKILL (invalid code signature) after an in-place update; app loops on "Driver: Install".
- [#895](https://github.com/bitgapp/eqMac/issues/895) — "Error: Timed Out", app does not respond.

**CPU and sleep**

- [#823](https://github.com/bitgapp/eqMac/issues/823) — ~100% CPU with AirPods.
- [#921](https://github.com/bitgapp/eqMac/issues/921) — eqMac "goes rogue", high CPU.
- [#1007](https://github.com/bitgapp/eqMac/issues/1007) — High CPU in `Core-Audio-Driver-Service.helper`.
- [#1023](https://github.com/bitgapp/eqMac/issues/1023) (13 comments) — App disabled / unresponsive after sleep; monitor speakers at max volume.
- [#971](https://github.com/bitgapp/eqMac/issues/971), [#972](https://github.com/bitgapp/eqMac/issues/972) — Not responding / output forgotten after sleep.
- [#903](https://github.com/bitgapp/eqMac/issues/903) — Prevents display sleep.

**macOS update breakage:** [#870](https://github.com/bitgapp/eqMac/issues/870) (Sonoma), [#885](https://github.com/bitgapp/eqMac/issues/885) (Sonoma), [#952](https://github.com/bitgapp/eqMac/issues/952) (Sequoia), [#992](https://github.com/bitgapp/eqMac/issues/992) / [#1003](https://github.com/bitgapp/eqMac/issues/1003) (Tahoe), [#1026](https://github.com/bitgapp/eqMac/issues/1026) (macOS 27 beta). Nearly every major macOS release produced a wave of issues.

**Root cause pattern:** the virtual default-output device. It intercepts all audio, including call audio. It must mirror every device change, sample-rate change and sleep/wake event. Any miss produces silence, loops or wrong volume.

---

## 2. Competitor landscape

Tech approach legend:
- **Driver** = HAL Audio Server Plug-in / virtual output device set as default.
- **Process tap** = Core Audio `AudioHardwareCreateProcessTap` + `CATapDescription` (macOS 14.2+; most projects require 14.4+ or 15+). No driver, no admin password. Needs the "Screen & System Audio Recording" (audio capture) permission.

| Product | Price | License | Tech | Per-app volume | EQ | Visualization | Call compatibility | Last activity |
|---|---|---|---|---|---|---|---|---|
| **eqMac** | Free / Pro $30/yr or $40 lifetime | Apache-2.0 (old v1.3.2 only); current app closed | Driver; optional process tap per device since v1.9.2 | Pro | Free: 10-band fixed. Pro: unlimited parametric | Pro spectrum analyzer | Poor (see 1.5); driverless mode may help (unverified) | v1.9.2, 2026-09 |
| **SoundSource 6** (Rogue Amoeba) | $49 one-time; upgrade $25 | Proprietary | Own capture tech ("ARK", macOS 14.5+). Whether it installs a plug-in: **unverified** (reports mention an "ARK plug-in") | Yes | 10-band per app and system; Headphone EQ; AU hosting | Not advertised | Testimonials mention per-app Zoom volume; no stated call guarantees | 6.2.0, 2026-11-11; macOS 15–27 |
| **Boom 3D** (Global Delight) | Approx. $15–20 one-time; also Mac App Store (free + IAP) and Setapp. **(unverified, prices differ)** | Proprietary | Driver **(unverified)** | Yes | Preset EQ + custom | Not central | App Store listing warns it "may not work when AirPlay and FaceTime are enabled" | Active (App Store) |
| **FxSound** | Free | AGPL-3.0 ([fxsound-app](https://github.com/fxsound2/fxsound-app)) | Windows only. Mac: only an unofficial community port (forum, 2026) **(unverified)** | No | Yes (Windows) | Yes (Windows) | n/a on Mac | Repo active, 2026-11-25 |
| **Background Music** | Free | GPL-2.0+ | Driver (BGMDriver) | Yes | No built-in EQ **(per README; unverified for v0.5)** | No | Known general conflicts with other drivers (eqMac [#387](https://github.com/bitgapp/eqMac/issues/387)) | v0.5.0, 2026-06; ~19.4k stars |
| **FineTune** ([ronitsingh10/FineTune](https://github.com/ronitsingh10/FineTune)) | Free (Ko-fi) | **GPL-3.0** | Process tap; macOS 15+ | Yes, up to 4x boost, per-app routing, multi-device output | 10-band, 20 presets, AutoEQ, loudness compensation | Menu-bar icon styles; **no spectrum analyzer** | Known problems: very quiet FaceTime/WhatsApp calls ([#113](https://github.com/ronitsingh10/FineTune/issues/113), [#426](https://github.com/ronitsingh10/FineTune/issues/426)), crackle in calls ([#102](https://github.com/ronitsingh10/FineTune/issues/102), fixed 1.3.2). Docs tell users to "ignore" calling apps | v1.9.0, 2026-07; ~10.3k stars; `brew install --cask finetune` |
| **MacMix** ([ljmng7/MacMix](https://github.com/ljmng7/MacMix)) | Free | GPL-3.0 | Process tap (per description) | Yes | Yes | Unknown | Unknown | 2026-11-21; 152 stars |
| **mixbar** ([lishuangqiang/mixbar](https://github.com/lishuangqiang/mixbar)) | Free | MIT | Process tap | Yes | No (per description) | Unknown | Unknown | 2026-11-15; 357 stars |
| **fader** ([pantafive/fader](https://github.com/pantafive/fader)) | Free | MIT | Process tap **(unverified)** | Yes + output switching | No | No | Unknown | 2026-11-13; 93 stars |
| **voulum** ([lucianodiisouza/voulum](https://github.com/lucianodiisouza/voulum)) | Free | MIT | Process tap **(unverified)** | Yes | Yes | Live meters | Unknown | 2026-11-11; 38 stars |
| **MacEQ** ([jatinindia/MacEQ](https://github.com/jatinindia/MacEQ)) | Free | MIT | Process tap, menu bar | No | System-wide EQ | Unknown | Unknown | 2026-11-01; 15 stars |
| **SoundMaxx** ([brimell/SoundMaxx](https://github.com/brimell/SoundMaxx)) | Free | MIT | Unknown | Unknown | 10-band parametric | Unknown | Unknown | 2026-04; 25 stars |
| Others (small) | Free | mostly MIT | Process tap | — | — | — | — | EQer (gingerbeardman, 11-band + hearing compensation), AudiosteerEQ (3-band, macOS 14.4+), eqmini, EqLume, Loudini, Unduck-Pro |
| **AudioCap** ([insidegui/AudioCap](https://github.com/insidegui/AudioCap)) | Free | BSD-2-Clause | Process-tap **sample code** (macOS 14.4+) | — | — | — | — | 2025-08; 513 stars. Good reference for the API |
| **BlackHole** | Free | GPL-3.0 (other) | Loopback driver | — | — | — | — | Reference only |

**Key observations**

1. The market moved from drivers to process taps in 2025–2026. FineTune (10k stars) is the de facto free open-source leader for per-app volume + EQ.
2. FineTune is GPL-3.0, macOS 15+, and has **no spectrum analyzer and no parametric EQ** (10 fixed bands). It has known call problems.
3. Dozens of small process-tap mixers appeared in 2026. Most have < 400 stars. Differentiation through "yet another per-app mixer" is weak.
4. No product markets itself as **call-safe**. This is an open position.

---

## 3. Pain points and opportunities

### 3.1 What users complain about

1. **Calls break.** No meeting audio, low mic, very quiet remote voice, echo. Cause: the app intercepts call audio (driver) or taps the call process (process tap) and breaks voice processing / echo cancellation / ducking.
2. **Device switching.** AirPods and Bluetooth loops, wrong device after reconnect, volume spikes, mute on connect.
3. **Sleep/wake.** App freezes or forgets output after sleep.
4. **Install and macOS updates.** Driver installs fail, admin password prompts, re-install loops after each macOS update.
5. **Paywall.** Parametric EQ, spectrum and per-app volume are paid in eqMac. SoundSource costs $49.
6. **Distortion and latency.** Crackle on notifications, latency growth, A/V desync on Bluetooth.
7. **CPU.** High CPU with AirPods or after long runtime.
8. **Volume keys stop working** when audio goes through a virtual device.

### 3.2 What a "simple, reliable, call-safe" app should do differently

1. **No driver.** Use process taps only. Never change the system default output device. If the app quits or crashes, audio continues normally ("fail open").
2. **Call-safe mode (core feature).**
   - Keep a built-in exclusion list for call apps: Microsoft Teams, Zoom, FaceTime, WhatsApp, Webex, Slack huddles, Discord, Google Meet in browsers **(browser handling needs research)**.
   - Never tap excluded processes. Their audio goes directly to the device.
   - Detect an active call: mic in use by a call app, or the device switches to HFP. Then pause processing automatically, or bypass all taps. Show a clear menu-bar state ("Call — EQ paused").
   - Hold the app's own duck exemption, so macOS call ducking does not make all tapped audio quiet. FineTune found the cause: coreaudiod ducks the tapping app's output client to 0.178; their fix is to hold its own duck request ([#426](https://github.com/ronitsingh10/FineTune/issues/426), PR #482). **(Verify the API before relying on it.)**
   - Never touch input devices or the microphone.
3. **Robust device handling.** Rebuild the tap/aggregate on any device, sample-rate, or HFP change. Debounce. Test AirPods connect, disconnect, sleep/wake.
4. **One-click global bypass** and a hotkey. Bypass must be instant and must never cause silence.
5. **Free features that eqMac charges for**: parametric EQ (peak, low/high shelf, low/high pass), spectrum analyzer, per-app volume, AutoEQ import (ParametricEQ.txt).
6. **Low CPU.** Process with vDSP/Accelerate biquads. Run the FFT for the spectrum only while the popover is visible.
7. **Native UI.** SwiftUI menu bar. No remote web UI. No account, no telemetry.
8. **Permissive license (MIT or Apache-2.0)** as a differentiator vs GPL FineTune/MacMix. Distribute via Homebrew cask and signed, notarized DMG.
9. **Scope discipline.** Do not add AU hosting, recording, or spatial audio in v1. The leading cause of eqMac bugs is breadth with one maintainer.

---

## 4. Naming

Checks per candidate (2026-11-26):
- **Cask**: `https://formulae.brew.sh/api/cask/<name>.json` (404 = free).
- **GitHub**: `gh search repos <name> --match name`, filtered to audio/music/mac descriptions.
- **Web/App Store**: web search. Trademark check is only a quick web look, **not a legal search**.

| # | Name | Cask | GitHub audio conflicts | App / trademark notes | Verdict |
|---|---|---|---|---|---|
| 1 | **Calmix** | free | none found | No app found | Clean. "Calm" + "mix" fits call-safe + mixer |
| 2 | **Trebl** | free | none found (only "Treble" iOS player, 17 stars) | "Trebl" no app found; "Treble" is a common word and used by others | Clean but hard to spell aloud |
| 3 | **Eqwell** | free | none found | No app found | Clean. "EQ well" — says what it does |
| 4 | **Equalia** | free | only non-audio repos (Rust macro, a game) | No app found | Clean, but longer |
| 5 | **Bandpass** | free | only DSP code samples | Generic filter term, weak as a trademark | Usable, hard to own |
| 6 | **Tuneline** | free | non-audio-tool repos (music game, lyrics) | No app found | Usable |
| 7 | **Earful** | free | several small "earful" repos (TTS, audiobook, YouTube Music player) | Slang meaning "a scolding" | Weak |
| 8 | **Tonebar** | free | **2 repos with the same idea** (`christianryn/tonebar`, `nplusp/tonebar`, both 0 stars, macOS EQ via taps) | — | Avoid: direct conflict |
| 9 | **Tonewell** | free | **2 repos** (`chauduyphanvu/tonewell`, `canlpy/tonewell`) — system-wide macOS EQ | — | Avoid: direct conflict |
| 10 | **Mixwell** | free | `aayush-kumar-2310/mixwell` — "per-app volume for your Mac" | — | Avoid: direct conflict |
| — | Hush, Contour | **taken** | — | Casks exist | Rejected |
| — | Tonic | free | `TonicAudio/Tonic` (563 stars), `AudioKit/Tonic` | Audio-library conflict | Rejected |
| — | Earshot | free | `Leonxlnx/earshot` (5.9k stars, sound effects) | — | Rejected |
| — | FineTune, MacMix, MacEQ, mixbar, fader, voulum, EqLume, Loudini | — | existing projects | — | Rejected |

### Recommended top 3

1. **Calmix** — No conflicts found in cask, GitHub or web. It communicates the two core values: *calm* (reliable, call-safe, no surprises) and *mix* (per-app volume). Short, easy to say, works as `brew install --cask calmix` and as a bundle ID.
2. **Eqwell** — No conflicts found. It says "EQ" directly, so search and App Store discovery are easier. Risk: people may read it as "equal". Pronunciation "ee-queue-well" is not obvious.
3. **Equalia** — No audio conflicts found. Clear link to "equalizer", sounds like a product. Longer (7 letters, 4 syllables).

Before you decide:
1. Run a USPTO/EUIPO trademark search for the chosen name in class 9 (software).
2. Check domain availability (`.app`, `.dev`).
3. Search the Mac App Store directly. Web search does not index it fully.
4. Reserve the GitHub org/repo and the Homebrew cask name early. New process-tap apps appear weekly.
