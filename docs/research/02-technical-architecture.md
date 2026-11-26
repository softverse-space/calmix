# 02 – Technical Architecture Research

Status: research draft, 2026-11-26
Scope: free, open-source macOS menu-bar app (Swift 6, SwiftUI) with a system-wide parametric EQ, a per-app volume mixer and a live spectrum view.
Hard requirement: the app must be **call-safe** (Microsoft Teams, Zoom, FaceTime, Webex, Slack huddles, browser calls).

Legend:
- **[verified]** – confirmed in Apple docs or in a primary source linked here.
- **[reported]** – stated by a third-party project or forum post; not confirmed by Apple.
- **[unverified]** – our inference or memory; validate in a spike before relying on it.

Clean-room rule: we describe approaches in our own words. We do **not** read or copy code from GPL projects (eqMac, BackgroundMusic, FineTune). Permissively licensed projects (AudioCap BSD-2, SonicFlow MIT, Fader MIT) may be read for API usage, but we write our own code.

---

## 0. TL;DR

- **Recommended capture/routing:** Core Audio **process taps** (`CATapDescription` + `AudioHardwareCreateProcessTap`) inside a **private aggregate device** whose main sub-device is the **current real output device**. Taps use `muteBehavior = .mutedWhenTapped`. One IOProc reads tapped audio, applies per-app gain, EQ, preamp and limiter, and writes to the real device.
- **No virtual driver, no change of the system default device.** Communication apps are excluded from the tap. While a microphone is in use, the app goes to **auto-bypass** (it destroys its taps, so audio flows natively).
- **Minimum macOS: 15.0 (Sequoia).** The tap API exists since 14.2, but 15.0 gives the Swift `AudioHardwareSystem` wrappers, the `Synchronization.Atomic` type and fewer early tap bugs. 14.4 is a possible fallback target if reach matters (see §1.5).
- **Top risks:** silent-tap failures with `.mutedWhenTapped`, TCC permission UX (no public preflight API), device/sample-rate churn (Bluetooth HFP), tap level attenuation on multichannel devices, and process discovery for helper processes.

---

## 1. Audio capture and routing options

### 1.1 (a) Virtual HAL driver (AudioServerPlugIn)

How it works: a user-space driver bundle is installed in `/Library/Audio/Plug-Ins/HAL/`. It publishes a virtual output device. The app sets that device as the **system default output**. All apps play into it. The app reads the loopback, processes it and plays it to the real device. eqMac and BackgroundMusic use this model.
Refs: Apple, [Creating an Audio Server Driver Plug-in](https://developer.apple.com/documentation/coreaudio/creating-an-audio-server-driver-plug-in); [eqMac](https://github.com/bitgapp/eqMac) (GPL); [BackgroundMusic](https://github.com/kyleneideck/BackgroundMusic) (GPL-2.0).

| Aspect | Assessment |
|---|---|
| Install friction | High. Needs admin password to write to `/Library/Audio/Plug-Ins/HAL/` and a `coreaudiod` restart. Uninstall must remove the driver, or a dead device stays. |
| Permissions | No TCC audio-capture prompt (the driver sees the audio by design). Admin rights at install. |
| Latency | Extra buffer stage (driver ring buffer + app IO). Typically tens of ms **[unverified]**. |
| Reliability | Fragile. If the app crashes or hangs, the default output still points at the virtual device → silence. Device switching must be emulated. System volume keys control the virtual device, so the app must emulate volume. |
| App Store / sandbox | Not possible in the Mac App Store (driver installation). Developer ID only. |
| Per-app volume | Possible (driver can identify client PIDs), but complex. |
| Sample rate / device switch | Virtual device has its own fixed or mirrored rate. Mismatch with the real device needs resampling. Every real device change needs the app to re-route. |
| **Call safety** | **Poor.** See §3. |

### 1.2 (b) Core Audio process taps (macOS 14.2+)

How it works: the app describes which processes to capture with `CATapDescription`. It creates a tap object with `AudioHardwareCreateProcessTap`. It then creates a **private aggregate device** that lists the tap (key `kAudioAggregateDeviceTapListKey`, sub-tap UID = tap UUID) and, optionally, real sub-devices. An IOProc on the aggregate device receives the tapped audio as input. With a mute behavior, the original audio of tapped processes does not reach the hardware, so the app can play a processed version instead.
Refs: Apple, [Capturing system audio with Core Audio taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps), [CATapDescription](https://developer.apple.com/documentation/coreaudio/catapdescription), [CATapMuteBehavior](https://developer.apple.com/documentation/coreaudio/catapmutebehavior), [AudioHardwareSystem](https://developer.apple.com/documentation/coreaudio/audiohardwaresystem) (Swift wrapper, macOS 15+), [AudioHardwareTap](https://developer.apple.com/documentation/coreaudio/audiohardwaretap).
Sample code: [insidegui/AudioCap](https://github.com/insidegui/AudioCap) (BSD-2), [sudara gist (Obj-C tap example)](https://gist.github.com/sudara/34f00efad69a7e8ceafa078ea0f76f6f), [makeusabrew/audiotee](https://github.com/makeusabrew/audiotee).

Key description options:
- **Global tap with exclusions**: `CATapDescription(stereoGlobalTapButExcludeProcesses:)` – captures all processes except the listed process object IDs. Always exclude our own process to avoid feedback **[verified, eqtune architecture]**.
- **Per-process tap**: `CATapDescription(stereoMixdownOfProcesses:)` – captures only listed processes.
- **Per-device tap**: `initWithProcesses:andDeviceUID:withStream:` – limits capture to one output device and stream **[reported, sudara gist]**.
- `isExclusive` flips the meaning of the process list (exclude vs include) **[reported]**.
- `isPrivate = true` – the tap is visible only to our process. Must match a private aggregate device **[reported]**.
- **Mute behavior** **[verified, Apple doc]**:
  - `.unmuted` – audio goes to hardware and to the tap (capture only; useful for visualization).
  - `.muted` – audio never goes to hardware while the tap exists.
  - `.mutedWhenTapped` – audio is muted **only while a client reads the tap**. This is the **fail-safe** choice: if our IOProc stops, the original audio comes back.

| Aspect | Assessment |
|---|---|
| Install friction | None. Plain app bundle. No admin password. No `coreaudiod` restart. |
| Permissions | Info.plist key `NSAudioCaptureUsageDescription`. macOS shows a "System Audio Recording" prompt; the grant appears under Privacy & Security → Screen & System Audio Recording ("System Audio Recording Only") **[verified for the key; UI wording reported]**. **No public API to check or request the permission**; AudioCap uses private TCC SPI behind a build flag **[reported, AudioCap README]**. We must not use private SPI. |
| Latency | Tap + playback in the same aggregate device share one clock, so there is no extra resampling ring buffer **[reported, eqtune]**. Expected added latency ≈ one IO buffer + device safety offsets, roughly 5–20 ms on wired/built-in output **[unverified – measure in Spike 1]**. With a Bluetooth device in the aggregate, the tap's latency rises to match the BT device **[verified, Apple engineer in forum 770218]** – irrelevant for playback EQ (BT is already slow) but relevant for A/V sync. |
| Reliability | Good when the app is down: no device is left behind; `.mutedWhenTapped` restores audio. Known issues: taps that deliver all-zero buffers after long uptime **[reported, forum 825780, macOS 26.5 beta]**; level attenuation on multichannel devices **[reported, forum 806799 and sudara gist]**. |
| App Store / sandbox | Public API. Sandbox compatibility is likely but **[unverified]**. We do not need the App Store. Developer ID + hardened runtime; check whether any audio entitlement is needed **[unverified – Spike 1]**. |
| Per-app volume | Yes. Taps are per-process. Process objects expose bundle ID and PID. SonicFlow (MIT) and Fader (MIT) do per-app volume this way **[reported]**. |
| Sample rate / device switch | Aggregate clock follows the main sub-device. On default-device change or rate change we rebuild the aggregate device (eqtune does this by polling every 100 ms **[reported]**; we use listeners + fallback poll). The tap is delivered at the aggregate rate with drift compensation on the sub-tap **[reported, sudara gist]**. |
| **Call safety** | **Good**, if we follow §3 (exclusions + auto-bypass). We never become the default device. |

### 1.3 (c) ScreenCaptureKit audio

How it works: `SCStream` with `SCStreamConfiguration.capturesAudio = true` delivers system or per-app audio as `CMSampleBuffer`s. `excludesCurrentProcessAudio` avoids self-capture.
Ref: [SCStreamConfiguration.capturesAudio](https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration/capturesaudio).

| Aspect | Assessment |
|---|---|
| Install friction | None. |
| Permissions | Screen Recording permission (heavier wording than audio-only). macOS 15 added periodic re-confirmation prompts for screen capture **[unverified – check current macOS 27 behaviour]**. |
| Latency | Higher; buffers are delivered on a dispatch queue, not a real-time IO thread **[unverified, typically tens of ms]**. |
| Reliability | Stable API, but designed for recording, not for live playback. |
| **Mute source** | **Not possible.** SCK cannot silence the original audio, so playing an EQ'd copy would double the sound. |
| Per-app volume | Capture only; cannot attenuate the original. |
| Verdict | **Not viable for EQ or volume.** Usable only as a capture fallback for visualization. |

### 1.4 Recommendation

Use **Core Audio process taps** with a private aggregate device. It is the only option that:
1. needs no driver install,
2. never touches the system default device,
3. fails safe (`.mutedWhenTapped`),
4. supports per-app gain,
5. lets us leave call apps completely untouched.

### 1.5 Minimum macOS version

| Target | Pro | Con |
|---|---|---|
| 14.2 | API exists | Early bugs (multichannel level halving reported on 14.2 **[reported]**); TCC prompt behaviour changed in 14.4 **[reported, SonicFlow/AudioCap]**. |
| 14.4 | Stable TCC prompt; AudioCap baseline | No `AudioHardwareSystem` Swift API; no `Synchronization.Atomic` → need C atomics or swift-atomics. |
| **15.0 (recommended)** | Swift `AudioHardwareSystem`/`AudioHardwareTap` wrappers; `Synchronization.Atomic` and `Mutex`; Fader and FineTune also target 15 **[reported]**. | Drops Sonoma users. |

Recommendation: **macOS 15.0**, Apple Silicon + Intel build (universal) unless a spike shows Intel problems. Re-evaluate 14.4 only if users ask.

---

## 2. Concrete pipeline

### 2.1 Topology

```
                 ┌───────────────────── Private aggregate device (one per output device) ─────────────────────┐
 App A ─┐        │                                                                                             │
 App B ─┼─► Global tap (exclude: self, call apps, per-app-tapped PIDs) ─┐                                       │
 App C ─┘        │                                                       ├─► IOProc ─► mix ─► EQ ─► preamp ─► limiter ─► Output streams ─► Real device
 App D ─────►    │  Per-process tap D (only when D gain ≠ 1.0) ─────────┘    (per-app gain on D's stream)       │   (main sub-device, clock master)
                 └─────────────────────────────────────────────────────────────────────────────────────────────┘
 Teams/Zoom ───────────────────────────────────── not tapped, plays natively ─────────────────────────────────────► Real device
```

Design choices:
1. **One aggregate device** per active output device. Main sub-device = current default output device (clock master). Sub-taps = 1 global tap + 0..N per-process taps.
2. **Global tap** with exclusions catches every new app immediately, without a rebuild.
3. **Per-process taps** are created only for apps whose volume slider ≠ 100 % (Fader does lazy tapping, which also delays the TCC prompt until first use **[reported]**). That process is then added to the global tap's exclusion list.
   - Whether multiple taps in one aggregate arrive as separate input streams in the IOProc: **[unverified – Spike 1]**. Fallback: one aggregate per tapped app + ring buffer to the main IOProc (SonicFlow model **[reported]**), at the cost of extra latency and drift handling.
   - Whether the tap description can be updated in place (`kAudioTapPropertyDescription` set) without rebuilding: **[unverified – Spike 1]**.
4. **IOProc** registered with `AudioDeviceCreateIOProcIDWithBlock` (queue `nil` → called on the HAL real-time thread). Input buffers = tap streams; output buffers = real device streams.
5. **Channel mapping**: taps are stereo mixdown. For devices with >2 output channels, write L/R to the first stereo pair (or the device's preferred stereo pair, `kAudioDevicePropertyPreferredChannelsForStereo`), silence the rest.
6. **Level calibration**: taps may be attenuated by 20·log10(stereo pairs) on multichannel devices **[reported, forum 806799]**. Add a per-device trim and verify with a test tone in Spike 1.

### 2.2 DSP chain (per IO cycle)

1. **Per-app gain**: multiply each per-process tap stream by its smoothed gain (linear ramp over the buffer to avoid zipper noise). `vDSP_vrampmul` or a simple loop.
2. **Mix** all streams into a stereo work buffer (preallocated).
3. **EQ**: cascade of biquads.
   - Coefficients: RBJ Audio EQ Cookbook (peaking, low shelf, high shelf, low/high pass, notch) – [W3C Audio EQ Cookbook](https://www.w3.org/TR/audio-eq-cookbook/). These match AutoEQ/EqualizerAPO filter semantics.
   - Implementation options:
     - **`vDSP_biquadm`** (multichannel, multi-section) – [Apple doc](https://developer.apple.com/documentation/accelerate/vdsp_biquadm). Supports setting target coefficients with built-in interpolation (`vDSP_biquadm_SetTargetsDouble`) for click-free changes **[verified API exists; ramp behaviour to test]**. Create setup on main thread; swap setups via atomic pointer (see §2.3).
     - **Own Transposed Direct Form II biquad** in a small C/C++ target or `@inline(__always)` Swift on `UnsafeMutablePointer<Float>`. Full control, trivial to test, 10 bands × 2 ch is cheap (< 1 % CPU **[unverified]**). eqtune uses TDF-II **[reported]**.
     - **`AVAudioUnitEQ`**: tied to `AVAudioEngine`; we do not use AVAudioEngine (it would want to own the device). One could instantiate the underlying N-band EQ AudioUnit and call its render directly, but coefficients are opaque, and AutoEQ fidelity is harder to guarantee. **Not recommended.**
   - Recommendation: **own TDF-II biquad cascade in double precision state**, with `vDSP_biquadm` as an optimisation candidate after profiling.
4. **Preamp**: global gain (dB). "Auto preamp" = −max(positive gain of the summed EQ curve) to prevent clipping.
5. **Limiter**: peak limiter with short look-ahead (≤ 1.5 ms) or a zero-latency soft clipper (tanh-style knee near 0 dBFS). Default: soft clipper (no added latency).
6. **Bypass crossfade**: 10–20 ms equal-power crossfade when toggling EQ on/off.
7. **Visualization tap**: copy the post-EQ stereo-summed mono into the SPSC ring buffer (§5) only when the popover is visible (atomic flag).

### 2.3 Real-time safety rules

Inside the IOProc **never**:
- allocate (no `Array` growth, no `String`, no class instance creation, no closures capturing new context);
- take a lock (`NSLock`, `os_unfair_lock`, `Mutex`, `DispatchQueue.sync`, `@MainActor` hop, `await`);
- call Objective-C / Foundation / Swift runtime dynamic features (no `print`, `os_log`, KVO, `NSNotification`, existential boxing, `as?` casts on protocols);
- touch the file system or make Core Audio property calls.

Parameter passing (main → RT):
- Immutable "DSP snapshot" structs (coefficients, gains, flags) are built on the main actor in preallocated slots (triple buffer). Publish with an atomic index (`Synchronization.Atomic<Int>`, macOS 15). RT thread reads the latest index at buffer start.
- Old snapshots are reclaimed only after the RT thread acknowledges a newer generation (atomic counter). No ARC release on the RT thread.
- RT → UI: lock-free SPSC ring buffer (levels, FFT input) + atomic counters for diagnostics (xruns, silence frames).

Swift 6 concurrency caveats:
- The IOProc block is a `@Sendable` closure executed off any actor. Capture only a `final class RealtimeEngine: @unchecked Sendable` that owns raw `UnsafeMutablePointer` storage. Document the invariants; this type is the only `@unchecked` escape hatch.
- Do not mark the engine `@MainActor`; the compiler would insert actor hops/isolation checks (`swift_task_isCurrentExecutor`) that can trap or block **[verified behaviour of Swift 6 dynamic isolation checks; exact cost unverified]**.
- Avoid generics/protocol witnesses in the hot path unless specialised (`@inlinable`, `@_specialize`).
- Swift has experimental `@_noLocks` / `@_noAllocation` performance annotations that make the compiler reject locking/allocating code **[unverified availability in Swift 6.4 – try in Spike 1]**. Alternative: put DSP kernel in a C target (clear RT guarantees, easy to unit test from Swift Testing).
- All Core Audio property listeners deliver on a dispatch queue we pass; forward to the main actor via `Task { @MainActor in … }` and do teardown/rebuild there.

### 2.4 Device and system events

| Event | Detection | Action |
|---|---|---|
| Default output device changes | Listener on `kAudioHardwarePropertyDefaultOutputDevice` (system object) + 1 Hz fallback poll | Fade out (10 ms), stop IOProc, destroy aggregate, rebuild with new main sub-device. Keep taps if possible; otherwise rebuild taps too. Target < 300 ms gap. |
| Device list changes (unplug) | `kAudioHardwarePropertyDevices` | Same as above. |
| Sample rate change on main device | `kAudioDevicePropertyNominalSampleRate` listener on the real device | Recompute all biquad coefficients for the new rate; rebuild aggregate if the stream format changed. |
| Stream format change (e.g., BT A2DP → HFP: 2 ch 48 kHz → 1 ch 16/24 kHz) | `kAudioDevicePropertyStreamFormat`/`kAudioStreamPropertyVirtualFormat` on output streams | Treat as call → enter auto-bypass (§3). |
| Bluetooth headphones | Device transport type `kAudioDeviceTransportTypeBluetooth`/`BluetoothLE` | Allowed in A2DP. Expect +100–250 ms total latency (BT itself). Prefer larger IO buffer on BT to avoid dropouts. Auto-bypass when its mic is opened (HFP). |
| Sleep / wake | `NSWorkspace.willSleepNotification` / `didWakeNotification` | Tear down before sleep. Rebuild 1–2 s after wake (devices re-enumerate). |
| `coreaudiod` restart | `kAudioHardwarePropertyServiceRestarted` | Drop all object IDs; full rebuild. |
| Tap delivers only zeros while processes run output | Watchdog: count consecutive all-zero tap buffers while any tapped process reports `kAudioProcessPropertyIsRunningOutput` | After N seconds, full rebuild (destroy IOProc → aggregate → tap, then recreate) **[workaround reported in forum 825780]**. Cannot distinguish true silence perfectly; keep threshold conservative and log it. |
| Permission denied / revoked | Tap creation fails, or tap delivers only zeros from the start | Show onboarding with a button to open the Privacy settings pane. Make sure we do not keep a `.mutedWhenTapped` tap open that silences audio **[behaviour with denied TCC unverified – Spike 1]**. |

System volume keys keep working because we play into the real device; we never own the volume.

---

## 3. Teams / Zoom call safety

### 3.1 Why driver-based EQ breaks calls (likely mechanisms)

Not confirmed from eqMac source (we did not read it). These are general Core Audio mechanisms **[unverified as root cause for eqMac specifically]**:

1. **Default device switching.** The virtual device becomes the system default output. Teams/Zoom either follow "System default" or remember the virtual device by UID. Any app restart, driver reload or crash changes the device under a running call. Teams reacts by reinitialising audio or reporting the device as disconnected.
2. **Voice processing I/O.** Call apps use Apple's voice-processing I/O unit (AEC, noise suppression), which builds its own aggregate of input + output device. With a virtual output, the echo reference is the virtual device, while the real speaker output is delayed by the driver loop → echo cancellation misaligns (echo, "robot voice", ducking of call audio).
3. **Bluetooth HFP sample-rate drop.** When the call opens the AirPods/BT mic, the headset switches from A2DP (stereo 44.1/48 kHz) to HFP (mono 16/24 kHz) **[reported, Apple Community + Microsoft Q&A]**. The virtual device stays at 48 kHz, the app must resample to a device that just changed format; the loop often stalls or the app re-routes mid-call.
4. **Teams selecting the virtual device as speaker** (or eqMac's device being chosen as input/output in Teams settings) → call audio goes through the EQ loop with extra latency, or to a dead device.
5. **Driver/`coreaudiod` restarts** during install/update kill audio for all apps, including an active call. Microsoft's own advice for Teams audio problems on Mac is to restart `coreaudiod` **[verified, [Microsoft Learn](https://learn.microsoft.com/en-us/microsoftteams/troubleshoot/teams-on-mac/teams-audio-issue-mac)]**.

### 3.2 Mitigations in our design

1. **Never change the system default output or input device.** No virtual device exists. The aggregate device is private (invisible to Teams).
2. **Exclude communication apps from all taps.** Their audio goes natively to the hardware with zero added latency, so their AEC reference stays correct.
   - Default exclusion list (bundle IDs; prefix match to catch helpers):
     - `com.microsoft.teams2` (new Teams), `com.microsoft.teams` (classic)
     - `us.zoom.xos`
     - `com.apple.FaceTime` and FaceTime's call daemon (`avconferenced`; exact process/bundle ID **[unverified]**)
     - `Cisco-Systems.Spark` (Webex) **[unverified]**, `com.webex.meetingmanager` **[unverified]**
     - `com.tinyspeck.slackmacgap` (Slack; huddles share the main app)
     - `com.hnc.Discord`, `com.skype.skype`, `com.google.Chrome.app.*` PWAs **[unverified]**
   - User-editable list in Settings.
   - Helper processes: resolve each audio process to its "owning" app (§4.3) before matching.
3. **Auto-bypass while a call is likely.** Bypass = **destroy all taps and the aggregate**, so every app plays natively (not just a flat EQ). Triggers (any of):
   - any input device has `kAudioDevicePropertyDeviceIsRunningSomewhere == true` (covers browser calls like Google Meet in Chrome, which we cannot exclude by bundle ID);
   - any process object reports `kAudioProcessPropertyIsRunningInput == true` (listener reportedly does not fire on macOS 15 **[reported, forum 770348]** → poll every 1 s as fallback);
   - output device format change to HFP (mono / ≤ 24 kHz);
   - optional: an excluded call app is frontmost/running (user setting).
   - Resume after the trigger has been gone for 3 s (hysteresis) to avoid flapping.
   - Setting "Keep EQ during microphone use" for users who record podcasts etc. Default: **off**.
4. **One-click panic bypass**: menu-bar left-click option / right-click menu item / global shortcut. Same code path as auto-bypass.
5. **Graceful teardown order**: fade out over one buffer → `AudioDeviceStop` → `AudioDeviceDestroyIOProcID` → `AudioHardwareDestroyAggregateDevice` → `AudioHardwareDestroyProcessTap`. Also on app quit, on `SIGTERM`, and via `applicationWillTerminate`. If the app crashes, `.mutedWhenTapped` and process-scoped tap ownership return audio to normal **[expected; verify crash behaviour in Spike 2]**.
6. **No `coreaudiod` restarts, no driver**, ever.

### 3.3 Why excluding Teams from the tap is safe

Teams talks to the real device directly, exactly as without our app. Our aggregate device also uses the real device as a sub-device; two clients on one device is normal Core Audio sharing. The only shared resource is the device's sample rate, which we follow and never set. Residual risk: Teams' AEC hears our EQ'd music as "other audio". This is identical to listening to music during a call without the app **[unverified that VPIO treats it identically – Spike 2]**.

---

## 4. Per-app volume

### 4.1 Enumerating audio processes

- `kAudioHardwarePropertyProcessObjectList` on `kAudioObjectSystemObject` → array of `AudioObjectID` (macOS 14+). Swift 15+: `AudioHardwareSystem.shared.processes`.
- Per process object:
  - `kAudioProcessPropertyPID` → `pid_t` (SDK 14.0+ **[reported, forum 798884]**),
  - `kAudioProcessPropertyBundleID` → `CFString` (may be a helper bundle ID),
  - `kAudioProcessPropertyIsRunningOutput` / `IsRunningInput` / `IsRunning`,
  - `kAudioProcessPropertyDevices` → devices the process uses.
- `kAudioHardwarePropertyTranslatePIDToProcessObject` → map a PID to a process object (used for tap creation).
- Listen on `kAudioHardwarePropertyProcessObjectList` for add/remove. Per-process `IsRunningOutput` listeners are unreliable on some versions **[reported, forum 770348]** → 1 Hz poll fallback (SonicFlow does this **[reported]**).
- Process objects exist only for processes that have touched Core Audio, so a new app appears after it starts audio.

### 4.2 Icons and names

- `NSRunningApplication(processIdentifier:)` → `localizedName`, `icon`, `bundleIdentifier`.
- For daemons without an `NSRunningApplication`, use `proc_name`/`proc_pidpath` and a generic icon.
- Cache icons by bundle ID; render as 16–20 pt images in the list.

### 4.3 Helper processes → parent app

Problem: Chrome, Edge, Safari (`com.apple.WebKit.GPU`), Electron apps (Teams, Slack, Discord) play audio from helper processes.

Strategy (in order):
1. **Bundle ID prefix**: `com.google.Chrome.helper` → `com.google.Chrome`. Strip known suffixes (`.helper`, `.Helper.Renderer`, `.helper.GPU`…).
2. **Parent PID chain**: `sysctl(KERN_PROC_PID)` → `kp_eproc.e_ppid`, walk up until an `NSRunningApplication` with `activationPolicy == .regular` is found.
3. **Containing bundle**: `proc_pidpath` → walk up the path to the outermost `.app` bundle.
4. **Safari/WebKit**: audio comes from `com.apple.WebKit.GPU` or similar shared XPC services; they are shared by all WebKit apps, so attribute to "Safari & Web Views" **[unverified exact process name on macOS 27]**.
5. The "responsible PID" SPI (`responsibility_get_pid_responsible_for_pid`) is private → **do not use**.

Group all processes of one app under one slider; create one per-process tap with all of that app's process object IDs.

### 4.4 Gain semantics

- Slider 0–100 % (optional boost to 150 %) mapped with a perceptual curve (e.g., dB = 40·log10(x) or cubic).
- Mute = gain 0 but keep the tap (so un-mute is instant).
- At 100 % and no EQ difference, the app stays in the global tap (no dedicated tap).
- Persist per-bundle-ID gains.

---

## 5. Visualization

1. **Capture**: RT thread writes post-EQ mono (L+R)/2 into an SPSC ring buffer (power-of-two capacity, e.g., 16 384 floats; atomic read/write indices; no locks). Writes happen only when `visualizerActive` atomic flag is true.
2. **Analysis thread**: a timer/`CADisplayLink`-driven task on a utility queue (not the RT thread) reads the latest 2048 or 4096 samples.
3. **FFT**: Accelerate. Preferred: `vDSP.DFT<Float>` (Swift overlay) or `vDSP_DFT_zrop_CreateSetup` for real input; legacy `vDSP_fft_zrip` with `vDSP_create_fftsetup` also fine. Create setup once. Refs: [vDSP DFT](https://developer.apple.com/documentation/accelerate/vdsp/dft), [Fast Fourier transforms](https://developer.apple.com/documentation/accelerate/fast-fourier-transforms).
4. **Window**: Hann (`vDSP.window(ofType:usingSequence:.hanningDenormalized…)`), 50 % overlap.
5. **Magnitude**: `vDSP.squareMagnitudes` → dB (`vDSP.convert(power:toDecibels:zeroReference:)`).
6. **Log-frequency bins**: 48–96 bands, edges spaced logarithmically from 20 Hz to 20 kHz (or 1/6-octave). For each band take max (or RMS) of FFT bins inside; for low bands with < 1 bin, interpolate. Precompute bin index tables on sample-rate change.
7. **Smoothing**: asymmetric ballistics – fast attack (~0.6), slow release (~0.1–0.2 per frame), plus peak-hold markers with 1–1.5 s decay.
8. **UI transfer**: analysis thread publishes a `[Float]` band array (preallocated, double-buffered) to the main actor at ≤ 60 Hz.
9. **Rendering**: SwiftUI `Canvas` inside `TimelineView(.animation(minimumInterval: 1/60, paused: !visible))`. 64 bars or a filled path is cheap in `Canvas` **[unverified CPU – target < 3 % on M1]**. Metal (`MTKView`) only if profiling shows `Canvas` too heavy.
10. **Pause** when the popover is closed (visibility callback flips the atomic flag; FFT task stops; `TimelineView` paused). Also pause in auto-bypass (no taps → nothing to show) or show "Bypassed".
11. Also draw the **EQ response curve** (sum of biquad magnitude responses, computed on the main thread with `vDSP` or closed form) over the spectrum.

---

## 6. App shell

### 6.1 Menu bar container

| | `MenuBarExtra(.window)` | `NSStatusItem` + `NSPopover`/`NSPanel` hosting SwiftUI |
|---|---|---|
| Code size | Minimal, pure SwiftUI ([MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra), macOS 13+) | More AppKit glue |
| Programmatic open/close | No public API **[verified absence as of our knowledge; recheck macOS 27 SDK]** | Full control |
| Right-click menu (e.g., quick bypass) | Not supported | Supported (`button.sendAction(on:)`) |
| Dynamic icon (bypass state, level) | Label view can change | Full control (`button.image`) |
| Visibility detection (pause visualizer) | `onAppear`/`onDisappear` of content (works in practice **[unverified reliability]**) | `NSPopoverDelegate` / window notifications |
| Keyboard shortcut to toggle | Hard | Easy |

Recommendation: **`NSStatusItem` + `NSPanel` (or `NSPopover`) hosting a SwiftUI root view.** Left-click = open panel, right-click = small menu (Bypass, Presets, Settings, Quit). Reason: call-safety needs a reliable one-click bypass and a global shortcut. Keep all content in SwiftUI.

### 6.2 Other shell items

- `LSUIElement = YES` in Info.plist (no Dock icon). Settings window via SwiftUI `Settings` scene or a plain `Window`; call `NSApp.activate()` when opening it.
- **Launch at login**: `SMAppService.mainApp.register()` / `.unregister()`, status via `.status` ([SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice), macOS 13+). Handle `.requiresApproval` by opening Login Items settings (`SMAppService.openSystemSettingsLoginItems()`).
- **Settings persistence**: small app settings in `UserDefaults` (`@AppStorage`); presets and per-app gains as JSON files in `~/Library/Application Support/<AppName>/`. Write atomically. Version the schema.
- **Presets JSON** (proposal):

```json
{
  "schemaVersion": 1,
  "id": "6F2C…",
  "name": "Sennheiser HD 600 (AutoEQ)",
  "preampDb": -6.2,
  "autoPreamp": false,
  "bands": [
    { "enabled": true, "type": "lowShelf",  "frequencyHz": 105, "gainDb": 5.5, "q": 0.7 },
    { "enabled": true, "type": "peaking",   "frequencyHz": 2900, "gainDb": -3.1, "q": 1.4 },
    { "enabled": true, "type": "highShelf", "frequencyHz": 10000, "gainDb": 2.0, "q": 0.7 }
  ],
  "source": { "kind": "autoeq", "file": "ParametricEQ.txt" }
}
```

  Band types: `peaking`, `lowShelf`, `highShelf`, `lowPass`, `highPass`, `notch`, `bandPass`. Limit: 16 bands. Optional mapping "output device UID → preset ID" for automatic per-headphone presets.

- **AutoEQ import** (EqualizerAPO-style `ParametricEQ.txt` produced by [AutoEq](https://github.com/jaakkopasanen/AutoEq)):

```
Preamp: -6.2 dB
Filter 1: ON LSC Fc 105 Hz Gain 5.5 dB Q 0.70
Filter 2: ON PK Fc 2900 Hz Gain -3.1 dB Q 1.40
Filter 3: ON HSC Fc 10000 Hz Gain 2.0 dB Q 0.70
```

  Parser rules: line-based, case-insensitive tokens; `ON`/`OFF`; types `PK`/`PEQ` → peaking, `LSC`/`LS` → low shelf, `HSC`/`HS` → high shelf, `LP`/`LPQ`, `HP`/`HPQ`, `NO` (notch). Ignore unknown lines with a warning. EqualizerAPO also allows shelf variants with dB/oct slope **[verified, [EqualizerAPO config reference](https://sourceforge.net/p/equalizerapo/wiki/Configuration%20reference/)]** – convert or reject. Use RBJ shelf formulas with Q (not S) to match AutoEQ **[unverified that AutoEQ assumes RBJ Q for shelves – check AutoEq docs in implementation]**. Also allow paste-from-clipboard. GraphicEQ.txt support is optional (later).

---

## 7. Distribution (open source)

### 7.1 Signing

| Option | User experience |
|---|---|
| **Developer ID + notarization** ([Apple: Notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)) | Opens normally. Costs 99 USD/year (Apple Developer Program). **TCC grants survive updates** because the designated requirement (Team ID + bundle ID) stays the same. |
| Ad-hoc / unsigned | macOS 15+ removed the Control-click "Open" bypass; users must go to System Settings → Privacy & Security → "Open Anyway" **[reported widely; verify on macOS 27]**. **Ad-hoc signatures change every build → the System Audio Recording permission is asked again after every update** **[unverified but expected from TCC code-requirement matching – test]**. |

Recommendation: **Developer ID + hardened runtime + notarization + stapling** from day one. The permission-re-prompt problem alone makes unsigned builds poor for an audio-tap app.

### 7.2 Channels

- **GitHub Releases**: notarized `.dmg` (or `.zip`) + Sparkle appcast.
- **Homebrew cask**: submit to `homebrew/cask` once the project has some traction (notability criteria) or run an own tap `brew install <org>/tap/<app>`. Homebrew has been moving to reject/deprecate casks that fail Gatekeeper (unsigned) **[unverified timeline – check docs.brew.sh]** → another reason to notarize. Ref: [Cask Cookbook](https://docs.brew.sh/Cask-Cookbook).
- **Sparkle 2** ([sparkle-project.org](https://sparkle-project.org), MIT) for in-app updates: EdDSA-signed appcast hosted on GitHub Pages/Releases. Sparkle works with sandboxed and non-sandboxed apps; we are non-sandboxed, so the simple setup is enough. Mark the cask `auto_updates true`.

### 7.3 CI (GitHub Actions)

1. Runner: `macos-latest` (or pinned `macos-26`/newer when Xcode 27 is available on hosted runners **[unverified image availability]**). Select Xcode with `xcode-select`.
2. On every PR: build, run Swift Testing unit tests (DSP: biquad response vs. reference, AutoEQ parser, preset codec, helper-process mapping logic). Core Audio integration tests cannot run meaningfully on hosted runners (no audio devices, no TCC) – keep them as manual spike scripts.
3. On tag `v*`: import Developer ID cert into a temporary keychain from encrypted secrets, `xcodebuild archive` + `-exportArchive`, `xcrun notarytool submit --wait` (App Store Connect API key), `xcrun stapler staple`, create DMG, sign Sparkle update with `sign_update`, publish release + appcast. Fader uses a similar tag-triggered pipeline **[reported]**.
4. Secrets live only in GitHub encrypted secrets; nothing in the repo.

### 7.4 License

| License | Fit |
|---|---|
| **MIT** | Simplest; compatible with Sparkle (MIT) and with AudioCap-style BSD references; allows forks and commercial reuse. |
| Apache-2.0 | Like MIT plus explicit patent grant and NOTICE handling. Slightly more paperwork. |
| GPL-3.0 | Would allow reading/reusing eqMac/FineTune code legally, but defeats the clean-room goal and blocks permissive reuse. |

Recommendation: **MIT** (or Apache-2.0 if patent clarity matters to the team). Being clean-room, we are free to choose permissive. Keep a `CONTRIBUTING.md` rule: no code from GPL audio projects (eqMac, BackgroundMusic, FineTune).

---

## 8. Risks, unknowns and spike plan

### 8.1 Risks and unknowns

| # | Risk | Impact | Mitigation |
|---|---|---|---|
| R1 | Tap silently delivers zeros while audio plays (forum 825780) → with `.mutedWhenTapped` the user hears silence | High | Zero-buffer watchdog + full rebuild; quick bypass; log diagnostics. |
| R2 | TCC permission UX: no public preflight API; denied state may look like silence | High | Onboarding screen, test-tone check after grant, deep link to Privacy pane; never use private TCC SPI. |
| R3 | Device churn: BT A2DP↔HFP, sample-rate changes, sleep/wake, `coreaudiod` restart | High | Listener + poll; rebuild path < 300 ms; auto-bypass on HFP. |
| R4 | Call apps still affected (VPIO/AEC, ducking) despite exclusion | High | Auto-bypass on any active input; Spike 2 with real Teams calls. |
| R5 | Level attenuation on multichannel devices (−6/−12 dB) | Medium | Per-device trim; test with HDMI/USB interfaces. |
| R6 | Multiple taps in one aggregate / in-place tap updates may not work as assumed | Medium | Spike 1; fallback to per-app aggregate + ring buffer. |
| R7 | Helper-process attribution (WebKit GPU, Electron) | Medium | Heuristics in §4.3; "Other" group. |
| R8 | Swift 6 RT safety (hidden allocations, isolation checks, ARC) | Medium | C DSP kernel or `@_noLocks`; Instruments "Audio" + "Allocations" on RT thread. |
| R9 | Power use (always-on IO) | Medium | Stop IOProc when no tapped process runs output for > 5 s; resume on output start (eqtune notes battery cost **[reported]**). |
| R10 | Undocumented API behaviour changes in new macOS versions (tap API still sparsely documented) | Medium | Beta testing each WWDC cycle; feature flags; quick bypass. |
| R11 | Apple Silicon only vs universal | Low | Build universal; test Intel once. |
| R12 | Developer ID cost/ownership for an open-source project | Low | Decide org account owner early. |

### 8.2 Spike plan (throwaway prototypes, in this order)

**Spike 1 – Tap + aggregate passthrough (2–3 days)**
1. Build a CLI/menu app (macOS 15 SDK) that creates a global tap (exclude self), `.mutedWhenTapped`, private aggregate with the default output as main sub-device.
2. Pass audio through unchanged. Measure added latency (loopback cable or mic + click track; compare tap on/off).
3. Add one biquad and a gain; confirm no glitches at 32/64/128/512-frame buffers.
4. Add a second, per-process tap to the same aggregate. Check whether it arrives as a separate stream. Check in-place description update.
5. Test: permission denied → what does the user hear? Kill -9 the app → does audio return instantly?
6. Test HDMI/USB multichannel device level; test sample rate 44.1 ↔ 48 ↔ 96 kHz switch in Audio MIDI Setup.
7. Check hardened runtime / entitlement needs and TCC re-prompt with ad-hoc vs Developer ID signing.
Exit criteria: latency < 20 ms on built-in speakers; clean recovery from device and rate changes; crash restores audio.

**Spike 2 – Teams/Zoom coexistence (2 days)**
1. Run Spike 1 build with exclusion list + auto-bypass on input activity.
2. Real calls in Teams (new client), Zoom, FaceTime, Google Meet in Chrome: built-in speakers + mic, wired headset, AirPods.
3. Check: no device prompts in Teams, no echo complaints from the far end, no dropouts at join/leave, correct bypass/resume timing, music in parallel sounds as before.
4. Record which process/bundle IDs each call app uses for audio (feeds §3.2 list).
Exit criteria: zero call disruptions in 10 test calls per app.

**Spike 3 – Bluetooth headphones (1 day)**
1. AirPods / other BT headphones: A2DP playback with EQ, then open mic (Teams, Voice Memos) → HFP switch → bypass → close mic → A2DP → resume.
2. Connect/disconnect BT during playback; sleep/wake with BT connected.
3. Long-run test (4 h) with watchdog logging for zero-buffer events (R1).
Exit criteria: no stuck silence; no stuck HFP mode caused by our app.

**Spike 4 – Visualizer cost (0.5 day)**
1. Ring buffer + FFT 4096 + 64-band `Canvas` at 60 fps in an `NSPanel`.
2. Measure CPU/energy in Instruments; confirm pause when hidden.
Exit criteria: < 3 % CPU on M1-class while visible, ~0 % when hidden.

---

## 9. References

Apple
- Capturing system audio with Core Audio taps – https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps
- CATapDescription – https://developer.apple.com/documentation/coreaudio/catapdescription
- CATapMuteBehavior – https://developer.apple.com/documentation/coreaudio/catapmutebehavior
- AudioHardwareSystem (macOS 15+) – https://developer.apple.com/documentation/coreaudio/audiohardwaresystem
- AudioHardwareTap – https://developer.apple.com/documentation/coreaudio/audiohardwaretap
- AudioHardwareProcess – https://developer.apple.com/documentation/coreaudio/audiohardwareprocess
- kAudioProcessPropertyIsRunningInput – https://developer.apple.com/documentation/coreaudio/kaudioprocesspropertyisrunninginput
- Creating an Audio Server Driver Plug-in – https://developer.apple.com/documentation/coreaudio/creating-an-audio-server-driver-plug-in
- ScreenCaptureKit capturesAudio – https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration/capturesaudio
- vDSP_biquadm – https://developer.apple.com/documentation/accelerate/vdsp_biquadm
- vDSP DFT – https://developer.apple.com/documentation/accelerate/vdsp/dft
- Synchronization.Atomic – https://developer.apple.com/documentation/synchronization/atomic
- MenuBarExtra – https://developer.apple.com/documentation/swiftui/menubarextra
- SMAppService – https://developer.apple.com/documentation/servicemanagement/smappservice
- Notarizing macOS software – https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution

Apple Developer Forums
- BT device in aggregate raises tap latency – https://developer.apple.com/forums/thread/770218
- IsRunningOutput/Input listeners not firing – https://developer.apple.com/forums/thread/770348
- Tap attenuation vs. stereo pair count – https://developer.apple.com/forums/thread/806799
- Tap delivers all-zero buffers – https://developer.apple.com/forums/thread/825780
- PID ↔ AudioObjectID availability – https://developer.apple.com/forums/thread/798884

Open-source projects (approach reference only)
- insidegui/AudioCap (BSD-2) – https://github.com/insidegui/AudioCap
- altuzar/SonicFlow (MIT, per-app volume with taps) – https://github.com/altuzar/sonicflow
- pantafive/Fader (MIT, per-app volume, macOS 15+) – https://github.com/pantafive/fader
- eqtune architecture (Rust, global tap EQ) – https://docs.rs/crate/eqtune/0.2.0/source/ARCHITECTURE.md
- makeusabrew/audiotee – https://github.com/makeusabrew/audiotee
- sudara tap gist – https://gist.github.com/sudara/34f00efad69a7e8ceafa078ea0f76f6f
- **GPL – do not read code:** eqMac https://github.com/bitgapp/eqMac, BackgroundMusic https://github.com/kyleneideck/BackgroundMusic, FineTune (GPL-3.0) https://github.com/ronitsingh10/FineTune

DSP / formats
- Audio EQ Cookbook (RBJ) – https://www.w3.org/TR/audio-eq-cookbook/
- AutoEq – https://github.com/jaakkopasanen/AutoEq
- EqualizerAPO configuration reference – https://sourceforge.net/p/equalizerapo/wiki/Configuration%20reference/

Calls / Bluetooth
- Microsoft: Teams audio issues on Mac – https://learn.microsoft.com/en-us/microsoftteams/troubleshoot/teams-on-mac/teams-audio-issue-mac
- AirPods stuck in 16 kHz / SCO – https://discussions.apple.com/thread/251360777
- Teams + AirPods HFP – https://learn.microsoft.com/en-us/answers/questions/5818998/microsoft-teams-not-connecting-to-airpods

Distribution
- Sparkle – https://sparkle-project.org
- Homebrew Cask Cookbook – https://docs.brew.sh/Cask-Cookbook
