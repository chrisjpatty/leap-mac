# LeapMac

Bring the **Leap Motion Controller** back to life on modern Apple Silicon Macs —
and map hand gestures (and gesture *sequences*) to keystrokes, shell commands, and
Shortcuts. Ships as a menu-bar app with a visual designer, plus a reusable Swift SDK.

The original Leap Motion ecosystem on macOS is long dead: BetterTouchTool dropped
Leap support around 2018 and the old SDK's gestures were deleted the same year. The
hardware still works fine — this rebuilds the missing software layer on top of
Ultraleap's current tracking runtime.

Verified end-to-end with an **original gen-1 controller** on **Apple Silicon / macOS 26**.

## Features

- **Gestures:** directional swipes (with 1/2/3/4-finger variants), pinch, grab.
- **Sequences:** chain gestures into one trigger — e.g. `swipe-down → grab`. Single
  gestures are just one-step sequences. Longest match wins; list order breaks ties.
- **Actions:** send a **keystroke** (with modifiers), run a **shell command**, or
  run a **macOS Shortcut**.
- **Designer window:** build sequences, **record** them live from your hand, drag to
  set priority, and watch a live test feed.
- **On-screen HUD:** flashes recognized gestures and fired sequence names
  bottom-center; gesture/sequence flashes toggle independently.
- **Menu-bar app** (`LeapMac.app`) or headless CLIs (`leap-bind`, `leap-monitor`).

## Requirements

- Apple Silicon Mac, macOS 14+ (developed on macOS 26).
- **Xcode** or the Swift toolchain (`swift --version` ≥ 6).
- An original Leap Motion Controller (gen-1) or Leap Motion Controller 2.

## Install (fresh Mac)

### 1. Install the Ultraleap tracking runtime

LeapC is Ultraleap's closed-source tracking library and can't be redistributed, so
you install their runtime once. It also provides a visualizer to confirm tracking.

1. Download **Ultraleap Hyperion** (macOS, Apple Silicon) from the
   [developer download page](https://developer.leapmotion.com/tracking-software-download).
   *(Despite the docs saying "Leap Motion Controller 2 only," it works with the
   original gen-1 controller in practice.)*
2. Open the **Ultraleap Control Panel → visualizer**, plug in your device, and
   confirm your hands track.

The SDK installs inside the app bundle at
`/Applications/Ultraleap Hand Tracking.app/Contents/LeapSDK`. If you put it
elsewhere, set `LEAPSDK_PATH` before building.

### 2. Clone and build

```sh
git clone https://github.com/chrisjpatty/leap-mac.git
cd leap-mac
swift test                    # sanity check — no hardware needed
./scripts/make-app.sh         # builds & signs build/LeapMac.app
```

`make-app.sh` auto-signs with your Developer ID or Apple Development identity if you
have one (recommended — see *Permissions* below), otherwise ad-hoc. Override with
`LEAPMAC_SIGN_ID="Apple Development: You (TEAMID)"`.

### 3. Run it

```sh
open build/LeapMac.app        # menu-bar icon appears (top-right)
```

Optionally drag `build/LeapMac.app` into `/Applications`.

### 4. Grant permissions

Keystroke actions need two macOS permissions. From the menu-bar icon:

1. **Authorize keystroke control…** — approve the *"control System Events"* prompt.
2. When prompted for **Accessibility**, open System Settings →
   **Privacy & Security → Accessibility** and enable **LeapMac** (the menu's
   *Open Accessibility Settings…* jumps you there). Quit & reopen LeapMac if needed.

You should then see **"✓ keystroke control authorized"** in the designer's live feed.
Shell/Shortcut actions don't need these permissions.

> **Why signing matters:** ad-hoc signatures change every rebuild, which makes macOS
> forget the permission grants. A stable identity (Developer ID / Apple Development)
> makes the grants persist across rebuilds. Any free Apple ID can create an Apple
> Development identity in Xcode → Settings → Accounts.

## Using the app

Open the **Designer** from the menu bar:

- **+** adds a sequence; select it to edit name, steps, and action.
- **Record** captures your gestures live into the step list. Or add steps manually
  and pick gesture / hand / finger-count / phase per step.
- **Drag** sequences to set priority (higher = wins ties; more-specific/longer
  sequences already win over general ones).
- The **live test feed** shows every recognized gesture and what fired — the fastest
  way to tune and confirm mappings.

Sequences are stored at `~/Library/Application Support/LeapMac/sequences.json`.
The default set maps swipe left/right/up to desktop switching and Mission Control.

## Transferring to another Mac

1. Do steps 1–4 above on the new Mac (install runtime, clone, build, grant perms).
2. Copy your mappings over:
   `~/Library/Application Support/LeapMac/sequences.json`.

That's it — the app rebuilds from source and your gesture mappings come across in
one file.

## CLI (optional, no GUI)

```sh
swift run leap-monitor              # print live tracking + recognized gestures
swift run leap-monitor --mock       # synthetic demo, no hardware
swift run leap-bind --dry-run       # show what your bindings WOULD do
swift run leap-bind                 # live: gestures drive your Mac
```

`leap-bind` uses a simpler one-shot binding file at
`~/Library/Application Support/LeapMac/bindings.json` (seeded on first run).

## Architecture

Everything above the hardware seam is **pure Swift and hardware-agnostic**, so the
gesture and sequence engines build and unit-test on any Mac — no device, no
proprietary SDK. The core emits `GestureEvent`s and binds nothing.

```
  LeapMac.app · leap-bind · leap-monitor      ← front-ends
  ──────────────────────────────────────
  LeapBindings   sequences, actions, matcher (JSON config)
  LeapGestures   recognition (swipe / pinch / grab), extensible & tested
  LeapCore       value types (Hand, Finger, Frame) + TrackingSource protocol
  ──────────────────────────────────────  ← hardware seam
  LeapDriver     LeapC-backed TrackingSource (arm64)
  CLeapC         system module → Ultraleap LeapSDK (libLeapC.dylib)
```

Extend recognition by conforming to `GestureRecognizer` and adding it to a
`GestureEngine`. Run `swift test` to exercise the gesture, sequence, and binding
logic (24 tests, no hardware required).

## Troubleshooting

- **"Connected" but no live data / gestures:** the Ultraleap service stalled (common
  after sleep/wake or a replug). Replug the device, or restart the service:
  `sudo launchctl kickstart -k system/com.ultraleap.tracking.service`. Confirm frames
  with `swift run leap-monitor`.
- **Sequence recognized (name flashes) but nothing happens:** keystroke permission
  isn't granted — run *Authorize keystroke control…* and enable LeapMac in
  Accessibility. The live feed shows the exact error.
- **Keystroke stopped working after a rebuild:** you're ad-hoc signed; use a stable
  signing identity (see *Permissions*).

## License

MIT — see [LICENSE](LICENSE).
