# LeapMac

A modern, open-source Swift SDK that brings the **Leap Motion Controller** back to
life on Apple Silicon Macs — and lets you map hand gestures to anything.

The original Leap Motion ecosystem on macOS is long dead: BetterTouchTool dropped
Leap support around 2018, the old SDK's built-in gestures were deleted in 2018,
and the open-source mappers all target an API that no longer exists. The hardware,
however, still works fine. This project rebuilds the missing software layer on top
of Ultraleap's current tracking runtime.

Verified end-to-end with an **original gen-1 controller** on an **M3 Max / macOS 26**.

## Layers

Everything above the hardware seam is **pure Swift and hardware-agnostic**, so the
gesture engine builds, runs, and unit-tests on any Mac — no device, no proprietary
SDK. The core library emits `GestureEvent`s and binds nothing; what gestures *do*
is a separate, optional layer.

```
  leap-bind CLI · menu-bar app (planned)   ← front-ends
  ─────────────────────────────────────
  LeapBindings   gesture → action (keystroke / shell / Shortcut), JSON config
  LeapGestures   recognition (swipe / pinch / grab), extensible & tested
  LeapCore       value types (Hand, Finger, Frame) + TrackingSource protocol
  ─────────────────────────────────────  ← hardware seam
  LeapDriver     LeapC-backed TrackingSource (arm64)
  CLeapC         system module → Ultraleap LeapSDK (libLeapC.dylib)
```

## Status

| Layer | State |
|-------|-------|
| `LeapCore`, `LeapGestures` | ✅ Working, 14 tests green |
| `LeapDriver` (real device) | ✅ Streaming live via LeapC |
| `LeapBindings` + `leap-bind` | ✅ Gestures drive macOS actions |
| `leap-monitor` | ✅ Live + `--mock` diagnostics |
| Menu-bar app | ⏳ Planned (GUI over `LeapBindings`) |

## Hardware setup

LeapC is Ultraleap's closed-source tracking library; it can't be redistributed, so
install their runtime once.

1. Install **Ultraleap Hyperion** (macOS, Apple Silicon) from the
   [developer download page](https://developer.leapmotion.com/tracking-software-download).
   Despite the docs saying "Leap Motion Controller 2 only," it works with the
   original gen-1 controller in practice.
2. Open the Ultraleap Control Panel → visualizer and confirm your hands track.
3. The SDK lands inside the app bundle at
   `/Applications/Ultraleap Hand Tracking.app/Contents/LeapSDK` (override with
   `LEAPSDK_PATH` if needed).

## Use it

```sh
swift test                          # no hardware needed
swift run leap-monitor              # print live tracking + gestures
swift run leap-bind --dry-run       # show what your bindings WOULD do
swift run leap-bind                 # live: gestures drive your Mac
```

`leap-bind` reads `~/Library/Application Support/LeapMac/bindings.json` (a starter
file is written on first run). Keystroke actions need Accessibility permission
(System Settings → Privacy & Security → Accessibility).

### Binding config

```json
{
  "bindings": [
    { "gesture": "swipe-right", "action": { "type": "keystroke", "key": "right", "modifiers": ["control"] } },
    { "gesture": "swipe-left",  "action": { "type": "keystroke", "key": "left",  "modifiers": ["control"] } },
    { "gesture": "pinch", "hand": "right", "action": { "type": "shortcut", "name": "New Note" } },
    { "gesture": "grab",  "hand": "left",  "action": { "type": "shell", "command": "open -a Safari" } }
  ]
}
```

- `gesture`: `swipe-left/right/up/down`, `pinch`, `grab`
- `hand`: `left` / `right`, or omit for either
- `phase` (pinch/grab only): `began` (default) or `ended`
- `action.type`: `keystroke` (`key` + `modifiers`), `shell` (`command`), `shortcut` (`name`)

## Extending recognizers

Conform to `GestureRecognizer` and add it to a `GestureEngine`:

```swift
let engine = GestureEngine(recognizers: [SwipeRecognizer(), PinchRecognizer(), MyRecognizer()])
for await gesture in engine.events(from: source) {
    // map gesture → your action
}
```

## License

TBD (intended open source).
