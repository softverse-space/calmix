# Design Direction — Calmix

**Calmix** is a free, open-source macOS menu-bar app: system-wide parametric EQ, per-app volume mixer and live spectrum.

Status: draft v2 · Mockup: [`mockup.html`](./mockup.html) (open in a browser; append `#simple`, `#call`, `#bypass`, `#silent`, `#perm`, `#settings`, `#help`, `#light` or `#dark` to preview a state; combine with commas, for example `#dark,help`). Icon study: [`icon-variants.html`](./icon-variants.html).

### Changes in v2 (owner decisions)

| # | Decision | Where |
|---|---|---|
| 1 | The app name is **Calmix**. | Header, menu-bar labels, accessibility labels |
| 2 | Advanced EQ allows **16 bands** (was 10). Simple mode stays a 10-band graphic EQ. | §3.2 Band strip, §8 |
| 3 | Excluded apps: **both** a list in Settings and a right-click toggle per mixer row. | §3.2 Mixer, §3.4 |
| 4 | **Per-output-device presets are P0.** Calmix loads the linked preset when the macOS output changes. | §3.3, §3.4 |
| 5 | Filter types get plain-language names, a label, tooltips and a "?" help. The cut-filter graph bug and the focus/selected confusion are fixed. | §3.2 Inspector, §3.2.1, §5 |
| 6 | Three menu-bar icon variants. Recommendation: keep **A · Curve & Node**. | §6 |

## 1. Direction in one sentence

**"Quiet Glass, Loud Signal"**: native macOS glass chrome that stays monochrome and calm, so that the only colour on screen is the audio itself — the curve, the bands and the live spectrum.

### Why we move away from eqMac Expert mode

The eqMac Expert view shows every parameter of every band at all times: 11 sliders, 11 Q knobs, 11 type buttons, 11 colour swatches, a filled area for every band and a black response line. It is powerful, but it has these problems:

| Problem in eqMac | Our decision |
|---|---|
| 11 filled band areas overlap and hide each other and the spectrum. | Draw only the **total response** as one gradient line. Fill only the **selected** band. |
| 11 vertical sliders duplicate what the graph already shows. | The **graph is the editor**. Drag nodes on it. One compact **inspector** shows the selected band. |
| Colour is random per band and does not mean anything. | **Colour = frequency.** A band's colour comes from its position on a warm-to-cool ramp. |
| Bright yellow/green fills fight with the content. | UI chrome uses only system labels and fills. Colour is for data. |
| No way to see why audio sounds wrong in a call. | **Call mode** banner and menu-bar icon state, with Teams/Zoom excluded from EQ. |

## 2. Design principles

1. **The graph is the interface.** Every Advanced edit can happen directly on the curve. Other controls are a precise alternative, not a duplicate.
2. **Colour is data.** Chrome is monochrome (system label/fill levels). Colour appears only on the curve, the band nodes, the spectrum and the level meters.
3. **Progressive disclosure.** Simple mode for most people; Advanced only when asked. The inspector shows one band, not all bands.
4. **Native first.** SF Pro, SF Symbols, system materials, system accent colour, standard controls (`Toggle`, `Picker`, `Menu`). It must feel like Control Center, not like a web app.
5. **Calm motion.** Springs for direct manipulation, short fades for state. The spectrum is the only constant motion, and it stops when nobody looks.
6. **Safe by default.** Auto headroom prevents clipping. Calls are protected automatically. Nothing surprising happens to audio without a visible state.

## 3. Popover

### 3.1 Container

- **Width:** 392 pt (allowed range 360–420 pt). Height grows with content; max ≈ 720 pt, then the Mixer list scrolls.
- **Window:** `MenuBarExtra(.window)` or an `NSPanel` anchored 6 pt under the status item, **no arrow** (Control Center style).
- **Material:** macOS 26: Liquid Glass (`.glassEffect()` on the container; controls use standard glass styles). macOS 14–15 fallback: `NSVisualEffectView` with `.popover` material, `.behindWindow` blending, `state = .active`.
- **Corner radius:** 16 pt. Inner padding: 12 pt. Section gap: 10–14 pt.
- **Closing:** click outside, `Esc`, or click the menu-bar icon again.

### 3.2 Information architecture (top to bottom)

```
┌───────────────────────────────────────────────┐
│ [glyph] Calmix                       (●  on ) │  Header
│         ▯ Edifier (Realtek USB2.0) ⌃⌄         │   power/bypass toggle, output device menu
├───────────────────────────────────────────────┤
│ [🔗 Edifier Room — Edited   ⌃⌄] [Simple|Adv]  │  Preset picker + mode
│ 🔗 Linked to Realtek USB2.0 Audio             │  Device link line
├───────────────────────────────────────────────┤
│ (call banner — only in Call mode)             │
├───────────────────────────────────────────────┤
│ Headroom −3.0 dB · auto          ±6 ±12 ±24   │
│   ~~~ live spectrum ~~~                        │  Graph (184 pt high)
│   ──●────●───curve───●──●───                   │
│   50  100  200  500  1k  2k  5k  10k           │
├───────────────────────────────────────────────┤
│ Advanced: (●80)(●180)(●420)(●2.5k)…›  6/16 (+ Add) │  Band strip (scrolls)
│ ┌ Band 3                         (on) 🗑 ┐   │  Inspector
│ │ [⌐ ⌐ ∩ ⌐ ⌐]  Bell (Peak)            (?) │   │   type + plain name + help
│ │ Raises or lowers a range around the frequency.│
│ │ FREQUENCY 420 Hz │ GAIN −1.5 dB │ WIDTH (Q) 1.20 │
│ Simple: 10 vertical sliders + Bass+/Vocal/Treble+/Flat
├───────────────────────────────────────────────┤
│ APPS  4 active                  Show all apps │  Mixer
│ [icon] Spotify                           78%  │
│        ━━━━━━meter━━━━━●──────           🔈   │
│ [icon] Microsoft Teams  ⛨ Excluded · call-safe│
├───────────────────────────────────────────────┤
│ 48 kHz · 32-bit · CPU 0.8 %            ⚙  ⋯  │  Footer
└───────────────────────────────────────────────┘
```

#### Header
- App glyph (30 pt, gradient of the frequency ramp), title "Calmix".
- **Output device** under the title as a small pop-up button. It shows the friendly device name (for example "Edifier (Realtek USB2.0)") and the SF Symbol of the device type: `laptopcomputer`, `hifispeaker`, `display`, `airplayaudio`, `tv`, `headphones`.
- The device menu lists the output devices. Each item shows its linked preset as a subtitle. Then "Device presets…" (opens Settings > Devices) and "Sound Settings…".
- **Power toggle** (standard `Toggle(.switch)`, accent colour) on the right. Off = EQ bypassed. Shortcut `⌘B`.

#### Toolbar
- **Preset picker** (pop-up button). Sections: *Built-in*, *My presets* (with the linked device as subtitle), then **"Use for this device"** (subtitle = system device name, checkmark when linked), "Save as New Preset… ⌘S", "Revert Changes", "Import AutoEQ / APO…". A changed preset shows "— Edited" in tertiary label colour.
- The leading icon of the picker is a **link** (`link`) when the preset is linked to the current device. Otherwise it is the list icon.
- **Device link line** under the toolbar (11 pt, `label-3`):
  - Linked: link icon + "Linked to Realtek USB2.0 Audio". If auto-load is off for this device, add "· auto-load off".
  - Not linked: broken-link icon + "Not linked to Realtek USB2.0 Audio" + small button **Use for this device**.
  - It uses the **system name** of the device, so the user can match it with macOS Sound settings.
- **Mode** segmented control: `Simple | Advanced`. The app remembers the last mode.

#### EQ section — Advanced mode
- **Graph** (full width, 184 pt): live spectrum behind, total response curve, band nodes. See §5.
- **Direct manipulation on the graph:**

  | Gesture | Action |
  |---|---|
  | Drag node | Horizontal = frequency, vertical = gain. Shelf nodes sit on their own curve (half gain at f₀). Cut filters move only horizontally. |
  | `⇧` + drag | Fine adjust (×0.2). |
  | Scroll / two-finger swipe over node | Width or Slope (Q). On a cut filter: slope in steps (12 → 24 → 36 → 48 dB/oct). Over empty graph: the selected band. |
  | Pinch over node (trackpad) | Q (alternative to scroll). |
  | Double-click node | Reset gain to 0 dB. |
  | Double-click empty graph | Add a bell band at that point (max 16 bands). |
  | Click node | Select it (inspector follows). |
  | Hover node | Tooltip: `3.20 kHz · +2.6 dB · Q 1.10`. |
  | Right-click node | Context menu: filter type, enable/disable, solo (listen), delete. |

- **Band strip (up to 16 bands):** one pill per band (colour dot + short frequency, e.g. `3.2k`). It is the non-drag way to select a band (WCAG 2.5.7) and a quick overview.
  - The pills sit in **one horizontal row that scrolls**. Do not wrap: wrapping makes the inspector jump down when a band is added.
  - Edge fades (mask, 15 %) show that more pills are hidden on that side.
  - A vertical mouse wheel scrolls the row sideways. Trackpad swipes work directly.
  - The selected pill always scrolls into view (after click on a node, keyboard selection or add).
  - **Outside the scroll area**, on the right: a counter `6/16` (SF Mono, `label-3`) and `+ Add`. `+ Add` is always visible. At 16 bands it is disabled with the tooltip "Max 16 bands".
  - `+ Add` puts a bell band at 0 dB in the widest free frequency gap.
- **Inspector (one band):** see §3.2.1.
- **Range switch** in the graph corner: ±6 / ±12 / ±24 dB. Default ±12.
- **Headroom chip** in the graph corner: automatic pre-gain = −(max boost), rounded to 0.5 dB. It shows "Bypassed" or "Paused for call" in those states.

#### 3.2.1 Band inspector

Layout, top to bottom:

1. **Row 1:** colour dot + "Band 3", spacer, enable switch, delete (`⌫`).
2. **Row 2:** filter-type segmented control (5 icons) + **plain-language name** as a text label ("Bell" + "(Peak)" in `label-3`) + a **"?"** button on the right.
3. **Row 3:** one sentence that says what the type does (11 pt, `label-2`). See the table below.
4. **Row 4:** three scrub fields. Their names change with the type.

**Filter-type control — selected vs focus.** The owner saw the focus ring on "Bell" while "High cut" had the selected fill. That looked like two selections. Fix:

- The control is a **radio group** (`role="radiogroup"` / SwiftUI `Picker(.segmented)`), not five independent buttons.
- **Roving focus:** only the selected segment is in the Tab order. Arrow keys move the selection and the focus together. So the focus ring and the selected fill are always on the same segment.
- Selected = raised fill (`fill-3`) + `label` colour + small shadow, like a native segmented control.
- Focus ring = 2 pt accent outline, outside the segment, only for keyboard focus (`:focus-visible`). It never fills the segment.

**Contextual fields:**

| Type | Field 1 | Field 2 | Field 3 |
|---|---|---|---|
| Bell | Frequency | Gain | **Width (Q)** — value + hint "wide / medium / narrow" (high Q = narrow) |
| Low / High shelf | Frequency | Gain | **Slope (Q)** — value + hint "gentle / medium / steep" |
| Low / High cut | Frequency | **Gain: "n/a · only removes"** (not focusable, no scrub, tooltip "n/a — cut filters only remove") | **Slope** — 12 / 24 / 36 / 48 dB/oct |

- Cut filters use Butterworth stages (Q 0.707 each). The user picks the slope, not Q. 12 dB/oct = 1 biquad, 24 = 2, 36 = 3, 48 = 4. Each stage counts toward the DSP budget, not toward the 16-band limit.
- Keep Gain visible but marked "n/a" for cut filters. If the field disappears, the layout jumps and the user thinks a value was lost.
- Drag horizontally on a field to scrub (`⇧` = fine). On Slope, every 25 pt of drag = one step.
- Double-click or `Return` = type a value. "1.2k" is accepted. A typed slope snaps to the nearest step.
- Arrow keys change the value. On Slope they step through the four values.

**"?" help popover.** The "?" button opens a small popover (300 pt wide, near-opaque `solid-bg` surface). It shows all five types, each with:

- a **mini-graph** (76 × 30 pt) drawn from the real filter maths: solid line = boost, dashed line = cut, dashed vertical line = the frequency,
- the name and the plain-language alias,
- one sentence (the "What it does" column below).

The current type is highlighted. The footer says: "Width (Q): a high value is narrow, a low value is wide. Slope: how steep the edge is. Cut filters have no gain." `Esc` or a click outside closes it.

#### Filter types explained

| Icon | Name (alias) | What it does (tooltip + inspector sentence) | Gain | Third field | Typical use |
|---|---|---|---|---|---|
| ⌐ rising | **Low cut** (high-pass) | Removes rumble below the frequency. | n/a — only removes | Slope, dB/oct | Rumble, desk thumps, small speakers that distort in deep bass |
| ¬ step down | **Low shelf** (Bass) | Raises or lowers everything below the frequency. | ±dB | Slope (Q) | More or less bass |
| ∩ bump | **Bell** (Peak) | Raises or lowers a range around the frequency. | ±dB | Width (Q): high = narrow | Fix one boomy or harsh range |
| ⌐ step up | **High shelf** (Treble) | Raises or lowers everything above the frequency. | ±dB | Slope (Q) | More or less treble / "air" |
| ¬ falling | **High cut** (low-pass) | Removes hiss and harshness above the frequency. | n/a — only removes | Slope, dB/oct | Hiss, harsh old recordings |

Use the same names everywhere: icon tooltip, inspector label, VoiceOver, node tooltip, right-click menu and the help popover.

#### EQ section — Simple mode
- Same graph, but nodes are fixed at 10 ISO octave frequencies (32 Hz … 16 kHz). Drag a node vertically, or use the slider under it.
- **10 vertical sliders** (±12 dB, 0.5 dB steps), value above, frequency below. The slider fill uses the band colour.
- **One-tap shapes:** Bass +, Vocal, Treble +, Flat.
- Simple uses 10 bell filters, Q 1.41.
- **Switching modes:** Simple → Advanced converts the 10 bands into editable bands. Advanced → Simple shows a confirmation "Simplify curve?" and fits the curve to 10 bands (least-squares) with Undo. In v1 the two modes may keep separate settings.
- Optional later: a "Tone" variant with three large sliders (Bass / Mid / Treble), for people who want even less.

#### Call-mode banner
- Shows when Teams, Zoom, FaceTime, Webex, Slack huddle or Meet in a browser has an active input+output stream, **and** EQ is auto-bypassed.
- Content: green phone icon, "Call in Microsoft Teams", "EQ paused so voices sound natural. It resumes when the call ends.", button **Keep EQ on**.
- The graph curve changes to a dashed grey ghost; the spectrum keeps running.
- When the call ends, the banner disappears and EQ resumes with a 300 ms gain ramp (no click).

#### Mixer section
- Header: "APPS", count ("4 active"), link "Show all apps" (shows apps with a saved volume even when silent).
- **Row** (44 pt): app icon 28 pt, app name, optional tag, value in %, mute button, horizontal **volume slider with the peak meter inside the track**:
  - Track 6 pt: base fill → volume fill (neutral) → post-fader meter (green → yellow → red) → peak-hold tick.
  - The meter can never pass the volume thumb, so the user sees directly what the slider does.
  - Thumb 16 pt white, like the system volume slider.
- **Mute:** `speaker.wave.2` / `speaker.slash`. Muted row: name and icon at 50 %, value "Muted", meter hidden.
- **Excluded apps** (Teams by default): green tag "⛨ Excluded · call-safe". Volume still works, EQ does not apply. During a call the tag changes to "● In call · EQ off" with a slow pulse.
- Sort: apps playing now first, then by last activity. Pinned apps stay listed.
- **Right-click a row** (or `⇧F10` / Menu key on its slider) opens a context menu:
  1. App name (header).
  2. **Exclude from processing (call-safe)** — checkmark when on.
  3. Pin to list.
  4. Reset volume (100 %).
  5. Separator, then **Manage excluded apps…** (opens Settings > Excluded apps).
  6. Later: "Route to device…".
- Toggling exclude shows a toast: "Spotify skips the EQ now · volume still works".
- The **excluded list in Settings** (§3.4) and the right-click toggle edit the **same** list. A change in one place shows at once in the other.

#### Footer (unchanged)
- Format status in SF Mono: `48 kHz · 32-bit · CPU 0.8 %`.
- Settings (⚙, `⌘,`), More (⋯): Launch at login, Check for updates, About, Quit (`⌘Q`).

### 3.3 Per-output-device presets (P0)

**Rule:** each output device can have one linked preset. When the macOS default output changes, Calmix loads that preset automatically.

Owner's devices (example data in the mockup):

| Friendly name (shown) | System name (macOS) | Type / symbol | Linked preset |
|---|---|---|---|
| MacBook Pro Speakers | MacBook Pro Speakers | Built-in · `laptopcomputer` | Laptop Clarity |
| Edifier (Realtek USB2.0) | Realtek USB2.0 Audio | USB · `hifispeaker` | Edifier Room |
| BenQ Monitor | BenQ monitor | DisplayPort · `display` | Monitor Speakers |
| Living Room | Living Room (AirPlay) | AirPlay · `airplayaudio` | Living Room |
| LG TV | LG TV | HDMI · `tv` | TV Dialogue |
| Headphones | External Headphones | Headphone jack · `headphones` | Headphones — AutoEQ (14 bands) |

- **Identify a device by its CoreAudio UID**, not by its name. Names are not unique (two USB DACs can be "USB Audio"). The friendly name is a user alias; Calmix suggests one when it knows the product (Realtek USB2.0 → "Edifier").
- **On output change:**
  1. If the current preset has unsaved edits, keep them as a **draft for the old device**. When that device comes back, restore the draft with "— Edited".
  2. If the new device has a linked preset and auto-load is on: load it with a 300 ms gain ramp (no click).
  3. If not: keep the current preset.
  4. Show a toast (only if the popover is open): **"Switched to Edifier (Realtek USB2.0) · preset “Edifier Room”"**, or "… · kept “Warm Vocal”". The toast can wrap to two lines; max width = popover − 24 pt.
  5. VoiceOver announcement with the same text.
- **New device, first time:** keep the current preset. Toast: "New output: LG TV · kept “Warm Vocal”" with the action **Link**.
- **"Use for this device"** (preset menu and link line) links the current preset to the current device. Toast: "“Bass Boost” now loads for Realtek USB2.0 Audio".
- One preset can be linked to many devices. A device has max one preset.
- **Virtual devices are ignored by default:** BlackHole, Loopback, Soundflower and old "(eqMac)" devices. Detect them by transport type `kAudioDeviceTransportTypeVirtual` plus a name list. Ignored devices do not show in the device menu, do not auto-load, and do not trigger a toast. Settings lists them greyed with the tag "Virtual · ignored".
- Do not change the menu-bar icon on a device change.

### 3.4 Settings window

A normal macOS settings window (`Settings` scene), 560 pt wide, toolbar tabs. The mockup shows it on ⚙ or with `#settings`.

**General:** launch at login, menu-bar icon, updates (not designed yet).

**Devices** — one table:

| Column | Content |
|---|---|
| Device | Type symbol, friendly name (editable on double-click), "Current" tag; system name and transport in `label-3` below |
| Linked preset | Pop-up: "None (keep current)", My presets, Built-in |
| Auto-load | Small switch. Off = remember the link but do not load it automatically |

- Rows: known devices first (connected ones on top), then ignored virtual devices (greyed, switch disabled).
- Under the table: checkbox **"Ignore virtual devices (BlackHole, Loopback, old “(eqMac)” devices)"**, on by default.
- Disconnected devices stay listed with "Last seen …" so the user can edit their link. Right-click a row: "Forget device".

**Excluded apps** — one list:

- Sentence: "Excluded apps skip the EQ. Their volume slider still works. Call apps are excluded by default. You can also right-click an app in the mixer."
- Rows: app icon + name, reason ("Default · call app" or "Added from the mixer"), **Remove** button.
- Defaults: Microsoft Teams, Zoom, FaceTime, Webex. "+ Add app…" opens an app picker.

## 4. Design tokens

### 4.1 Colour — chrome (semantic, follow system)

Use SwiftUI semantic colours. The hex values are what the mockup uses.

| Token | SwiftUI | Dark | Light |
|---|---|---|---|
| `label` | `.primary` | `rgba(255,255,255,.92)` | `rgba(0,0,0,.86)` |
| `label-2` | `.secondary` | `rgba(235,235,245,.62)` | `rgba(60,60,67,.68)` |
| `label-3` | `.tertiary` | `rgba(235,235,245,.38)` | `rgba(60,60,67,.45)` |
| `fill-1/2/3` | `.quaternary` … `.tertiary` fill | white 6 / 10 / 16 % | black 4 / 7 / 11 % |
| `separator` | `Color(nsColor: .separatorColor)` | white 9 % | black 9 % |
| `card` | `.fill.quinary` on glass | white 5.5 % | white 55 % |
| `solid-bg` | menus, help popover, settings (near-opaque, stays legible over busy content) | `rgba(38,38,43,.97)` | `rgba(248,248,250,.97)` |
| `graph-bg` | custom | black 30 % | white 62 % |
| `accent` | `.accentColor` (user's system accent) | `#0A84FF` | `#007AFF` |
| `green` (meter, call) | `.green` | `#30D158` | `#28A745` |
| `yellow` (meter) | `.yellow` | `#FFD60A` | `#E0A800` |
| `red` (meter clip, mute) | `.red` | `#FF453A` | `#FF3B30` |

Rule: never use a raw hex in a view. Read tokens from one `Theme` type.

### 4.2 Colour — frequency ramp (band colour scale)

A band's colour = ramp value at its log-frequency position (20 Hz → 20 kHz). Bass is warm, treble is cool. The same ramp colours the spectrum fill, the response line, nodes, band pills and Simple slider fills.

| Stop | Position | ~Freq | Dark | Light |
|---|---|---|---|---|
| 0 | 0.0 | 20 Hz | `#FF9F0A` orange | `#F08A00` |
| 1 | 0.2 | 80 Hz | `#FF375F` pink | `#F2295A` |
| 2 | 0.4 | 315 Hz | `#BF5AF2` purple | `#A845D6` |
| 3 | 0.6 | 1.25 kHz | `#5E5CE6` indigo | `#5856D6` |
| 4 | 0.8 | 5 kHz | `#0A84FF` blue | `#007AFF` |
| 5 | 1.0 | 20 kHz | `#64D2FF` cyan | `#1FA2D6` |

- Interpolate in OKLab in the app (the mockup uses sRGB).
- Colour is never the only cue: nodes also show the band number when selected; pills show the frequency text.

### 4.3 Typography

| Role | Font | Size / weight |
|---|---|---|
| Title | SF Pro Text | 13 pt semibold |
| Body, rows | SF Pro Text | 12.5–13 pt regular/medium |
| Secondary, device | SF Pro Text | 11.5 pt regular, `label-2` |
| Section header | SF Pro Text | 11 pt semibold, uppercase, +0.05 em, `label-3` |
| Field caption | SF Pro Text | 10 pt semibold, uppercase |
| Numeric values | **SF Mono** (`.monospaced()`) | 13 pt (fields), 10–11 pt (axes, %), tabular digits |

Use SwiftUI text styles (`.callout`, `.caption`, …) so Dynamic Type-like scaling in Accessibility settings works. All numbers use `.monospacedDigit()` so values do not jump while scrubbing.

### 4.4 Spacing and radii

- Grid: 4 pt. Tokens: 4, 8, 12, 16, 20, 24.
- Radii: popover 16, card/graph 12, control 7, inner button 5–6, pill = full.
- Hit targets: min 24×24 pt for pointer (macOS), nodes have a 14 pt hit radius.

### 4.5 Motion

| Use | Spec | SwiftUI |
|---|---|---|
| Popover open | scale 0.97 → 1, fade, 380 ms | `.spring(response: 0.38, dampingFraction: 0.86)` |
| Popover close | fade, 140 ms (exit faster than enter) | `.easeOut(duration: 0.14)` |
| Toggle, segment, selection | 220 ms | `.snappy` |
| Node drag | no animation, follow the pointer 1:1 | — |
| Node release / reset | spring | `.spring(response: 0.3, dampingFraction: 0.8)` |
| Banner in | slide 4 pt + fade, 380 ms | `.spring` + `.transition(.move(edge: .top).combined(with: .opacity))` |
| Toast | 3.2 s visible | — |
| Audio gain changes | 30 ms ramp (bypass/call: 300 ms) | DSP, not UI |

**Reduced Motion** (`accessibilityReduceMotion`): spectrum updates at 10 fps with no peak-hold dots, all transitions are cross-fades, no scale, no pulsing dot.

## 5. Visualization spec

### Axes
- **X:** log frequency, 20 Hz – 20 kHz. Major grid and labels: 50, 100, 200, 500, 1k, 2k, 5k, 10k. Minor grid: 1–9 × each decade at very low opacity.
- **Y (EQ):** ±range dB (default ±12). Grid every 6 dB (±6 range: 3 dB; ±24: 12 dB). 0 dB line is stronger. Labels on the right edge, inside the plot.
- Labels: SF Mono 9.5 pt, `label-3`, inside the plot (no outside margins).

### Spectrum (behind the curve)
- Source: **post-EQ** output of the system tap, so the user sees the effect of the EQ.
- FFT 4096 at 48 kHz, Hann window, 50 % overlap. Map to ~110 log-spaced bins (≈ 1/11 octave), then a 5-tap spatial smoothing.
- Time smoothing: fast attack (~20 ms), slow release (~250 ms).
- Visual Y range: −74 … −10 dBFS, independent of the EQ range.
- **Style:** filled area with the frequency ramp at 38–40 % opacity, faded to 15 % at the bottom; a 1 pt edge line at 45 %.
- **Peak hold:** small 2×1 pt dots per bin; hold 0.8 s, then fall 22 dB/s.
- **Frame rate:** 60 fps (ProMotion: up to 120 fps is allowed, but cap FFT work at 60 Hz).
- **Pause:** stop FFT and drawing when the popover is closed, when the screen locks, and when the window is occluded. The audio tap for the EQ keeps running; only analysis stops. Target < 1 % CPU while open.
- Implementation: `Canvas` + `TimelineView(.animation)` in SwiftUI, or a Metal layer if profiling needs it. Compute FFT with Accelerate (`vDSP`).

### Curve
- Total response = sum of the dB magnitudes of the RBJ biquads (peaking, low/high shelf, HPF/LPF), evaluated at ~300 log points. A cut filter with slope N dB/oct counts N/12 Butterworth stages. Recompute only when parameters change.
- **Clip all curve drawing to the plot area** (from the top label row to the frequency-label row). Values outside ±range never draw below the plot.
- **Line:** 2.25 pt, stroke with the frequency ramp, soft glow (white 35 % blur 8 in dark; black 15 % in light).
- **Fill:** between curve and 0 dB, ramp at 10 %.
- **Selected band:** its own curve filled in its colour at 16 %, outline 55 %. The outline is the band curve only, not the closing edges of the fill.
- **Selected cut filter:** no solid fill. Use a vertical fade from 20 % at 0 dB to 0 % at the plot bottom. *Bug fixed in v2:* the old mockup clamped the cut response (→ −∞ dB) below the plot and filled it to the canvas edge. That drew a dark-blue arc under the 0 dB area.
- **Nodes:** 5.5 pt radius, band colour, 1.75 pt white ring. Hover 6.5, selected 7.5 with band number and a 22 % halo. Disabled band = hollow ring.
- **Bypassed / call:** dashed `label-3` line, grey nodes, graph desaturated.

## 6. Menu-bar icon

Template image (monochrome, macOS tints it for light and dark menu bars), 22 × 16 pt artboard, 1.6 pt stroke. Shapes, not colour, show the state. Option-click on the icon toggles bypass without opening the popover. See all variants at 16 / 18 / 22 px, in light and dark menu bars, in all states, with app-icon concepts: [`icon-variants.html`](./icon-variants.html).

### 6.1 Variants

| Variant | Glyph | App-icon concept (1024 squircle) | Pros | Cons |
|---|---|---|---|---|
| **A · Curve & Node** — *recommended* | The current icon: EQ curve with one filled handle | Dark indigo body, faint grid, curve stroked with the frequency ramp, white handle | Unique in the menu bar. Same story as the main graph. Clear at 16 px. | Says "EQ" more than "mixer". |
| B · Mixer Faders | Three fader tracks with knobs at different heights | Frequency-ramp gradient body, three white faders | Strongest at 16 px. Shows the per-app mixer. | Generic; close to SF Symbol `slider.vertical.3` and many utility icons. |
| C · Calm Bars | Five rounded bars rising and settling (low–high–low) | Dark body, five bars in the band colours | Soft and brand-like ("calm"). Hints at the spectrum. | Close to the system `waveform` symbol (Dictation, Voice Memos). 16 px is at the limit. |

**Recommendation: A.** Keep the current icon. It is distinct, it ties the menu bar to the graph, and its node gives a clear anchor for state marks. Use B only if user tests show that people do not find the mixer.

### 6.2 States (same rules for all variants)

| State | Glyph | Accessibility label |
|---|---|---|
| **On** | Full glyph | "Calmix — on" |
| **Bypassed** | Glyph at 45 % + diagonal slash; the glyph is knocked out 1.2 pt around the slash | "Calmix — bypassed" |
| **Call mode** | Glyph at 50 % + solid 6 pt dot top-right; the glyph is knocked out around the dot | "Calmix — paused for call" |
| Popover open | Standard menu-bar highlight behind the icon | — |

Export as a PDF/SVG template asset (`isTemplate = true`). Check 16 px on a non-Retina display: strokes must land on whole pixels.

## 7. Accessibility

- **VoiceOver**
  - The graph is one `accessibilityElement(children: .contain)`; each node is an element with `accessibilityLabel` "Band 4, Bell" and `accessibilityValue` "3.2 kilohertz, plus 2.6 decibels, width Q 1.1". A cut filter says "slope 24 decibels per octave" and no gain.
  - The filter-type control is a radio group; each segment has the plain name as its label ("Low shelf (Bass)").
  - Nodes support `accessibilityAdjustableAction` (gain) and custom actions: "Increase frequency", "Decrease frequency", "Wider", "Narrower", "Reset gain", "Delete band".
  - App rows: "Spotify, volume 78 percent, playing"; mute is a toggle with "Mute Spotify".
  - Banner and device change use `AccessibilityNotification.Announcement`.
- **Keyboard** (graph focused)
  - `←/→` frequency by 1/12 octave (`⇧` = 1/3 octave).
  - `↑/↓` gain by 0.5 dB (`⇧` = 2 dB).
  - `⌥↑/⌥↓` Q.
  - `⌥↑/⌥↓` on a cut filter: slope step.
  - `1`–`9` select bands 1–9. `[` / `]` select the previous / next band (needed for bands 10–16). `0` reset gain. `⌫` delete band. `Tab` moves to the next control.
  - Filter-type control: arrow keys change the type; focus and selection move together.
  - Mixer row: `⇧F10` or the Menu key opens the row context menu.
  - Mixer slider: arrows ±2 % (`⇧` ±10 %), `M` mute.
- **No drag-only actions:** every drag has a band pill, scrub field, typed value or keyboard path (WCAG 2.5.7).
- **Contrast:** text ≥ 4.5:1 on glass in both themes; check with "Reduce transparency" on (then use opaque `windowBackgroundColor`). Grid lines are decorative.
- **Increase Contrast:** node ring 2.5 pt, grid +50 % opacity, curve without glow.
- **Reduced Motion:** see §4.5.
- **Colour blindness:** band identity uses number + frequency text, not only hue. Meter uses position, with the peak tick as a second cue.

## 8. Empty, error and edge states

| State | What the user sees |
|---|---|
| **No permission** (System Audio Recording not granted) | Header stays. Body is replaced by a card: waveform icon, "Allow system audio access", one sentence of why, **Open System Settings…**, link "Why is this needed?". Re-check when the popover opens. |
| **Nothing playing** | Spectrum falls to silence. Mixer shows: speaker icon, "Nothing is playing", "Apps appear here while they make sound. Pinned apps stay listed." |
| **Device changed** | Toast at the bottom of the popover: "Switched to Edifier (Realtek USB2.0) · preset “Edifier Room”" (or "kept “Warm Vocal”"). Header device name, device symbol and link line update. If the popover is closed, show nothing; the icon does not change. See §3.3. |
| **Output is a virtual device** (BlackHole etc.) | No auto-load, no toast. Header shows the device name with a "Virtual" chip; the link line says "Virtual device · ignored". |
| **Preset not linked to this device** | Link line: "Not linked to Realtek USB2.0 Audio" + **Use for this device**. |
| **Device not supported / exclusive mode** | Inline warning chip in the graph corner (orange): "Can't process this device". Link to help. |
| **Call mode** | Banner (§3.2), dashed curve, icon dot, Teams row "In call · EQ off". |
| **Bypassed** | Switch off, desaturated graph, dashed curve, headroom chip "Bypassed", icon slash. |
| **Clipping risk** (auto headroom off) | Headroom chip turns orange: "+2.5 dB over — enable auto headroom". |
| **Max bands (16)** | `+ Add` stays visible but disabled, tooltip "Max 16 bands". Double-click on empty graph shows the toast "Max 16 bands". |
| **Cut filter selected** | Gain field "n/a · only removes", third field "Slope" in dB/oct, graph fill fades (no solid area). |

## 9. Grounding and references

- Searched the `ui-ux-pro-max` database: design-system query (audio utility, dark, dense), chart (`real-time spectrum` → *Streaming Area Chart*, Canvas, pause control, not colour-only), UX (`dragging movements` → single-pointer alternative; `reduced motion`), SwiftUI stack (`accessibilityReduceMotion`, `accessibilityLabel`, `withAnimation`/springs) and palettes (music/audio dark: deep background + green "play" accent).
- **Kept** from the database: dark default with high-contrast text, visible focus, reduced-motion support, Canvas for streaming data, green for "live/OK".
- **Rejected** from the database: its landing-page pattern and its web fonts (JetBrains Mono / IBM Plex). A menu-bar utility must use SF Pro / SF Mono and system materials to feel native.
- Apple design guidance applied: system materials and vibrancy, label hierarchy instead of custom greys, springs for direct manipulation, exit faster than enter, template menu-bar image, Reduce Motion / Reduce Transparency / Increase Contrast.
- Interaction model inspired by pro parametric EQs (direct node editing on the curve) but limited to one inspector, max 16 bands, and a Simple mode.
- v2: Apple guidance on segmented controls / radio groups (one selection, focus follows selection), menu-bar template images, and "direct, specific labels" (plain filter names instead of jargon).

## 10. Open questions

Resolved in v2: max bands (16), excluded apps (both list and right-click), per-device presets (P0).

1. Mixer volume above 100 % (per-app boost)? Proposal: no in v1.
2. Simple → Advanced conversion: share one curve, or keep separate settings in v1?
3. Does "Simple" mode also link per device, or only Advanced presets? Proposal: a preset holds both, so the link covers both.
4. Should unsaved per-device drafts survive an app restart? Proposal: yes, store them with the device UID.
5. Friendly device names: auto-suggest from USB vendor/product IDs, or always ask the user?
6. Menu-bar icon: confirm A, or run a 5-person preference test of A vs B.
