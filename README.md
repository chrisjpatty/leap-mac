# LeapMac

A modern, open-source Swift SDK that brings the **Leap Motion Controller** back to
life on Apple Silicon Macs — and lets you map hand gestures to anything.

The original Leap Motion ecosystem on macOS is long dead: BetterTouchTool dropped
Leap support around 2018, the old SDK's built-in gestures were deleted in 2018,
and the open-source mappers all target an API that no longer exists. The hardware,
however, still works fine. This project rebuilds the missing software layer on top
of Ultraleap's current tracking runtime.

## What it is

A small, layered library. Everything above the hardware seam is **pure Swift and
hardware-agnostic**, so the gesture engine builds, runs, and unit-tests on any Mac
— no device and no proprietary SDK required.

```
  Your app / menu-bar app   ← you decide what gestures DO (keystrokes, scripts, …)
  ─────────────────────────
  LeapGestures   gesture recognition (swipe / pinch / grab / …), extensible
  LeapCore       value types (Hand, Finger, Frame) + TrackingSource protocol
  ─────────────────────────  ← hardware seam
  LeapDriver     LeapC-backed TrackingSource (arm64)
  CLeapC         system module → Ultraleap LeapSDK (libLeapC.dylib)
```

The library **emits `GestureEvent`s and binds nothing**. Consumers own the actions.

## Status

| Layer | State |
|-------|-------|
| `LeapCore`, `LeapGestures` | ✅ Working, tested (`swift test`) |
| `leap-monitor --mock` | ✅ Working — full pipeline, no hardware |
| `LeapDriver` (real device) | 🚧 Stub — wired to LeapC once the runtime is installed |
| Reference menu-bar app | ⏳ Planned |

## Try it now (no hardware)

```sh
swift test
swift run leap-monitor --mock
```

## Hardware setup

LeapC is Ultraleap's closed-source tracking library; it can't be redistributed, so
you install their runtime once. It also gives you a visualizer to confirm your
device tracks.

1. Install the Ultraleap tracking software for macOS (Apple Silicon). The original
   gen-1 controller is known to track via **Gemini V5.2**; **Hyperion v6.2** is the
   current official download (officially targets Leap Motion Controller 2 — try it
   first, fall back to Gemini if your gen-1 isn't recognized).
2. Open the Ultraleap Control Panel → visualizer and confirm your hands track.
3. Verify the SDK landed at `/Library/Application Support/Ultraleap/LeapSDK`
   (override with `LEAPSDK_PATH` if installed elsewhere).
4. `swift run leap-monitor` — prints recognized gestures from the live device.

## Extending

Conform to `GestureRecognizer` and add it to a `GestureEngine`:

```swift
let engine = GestureEngine(recognizers: [SwipeRecognizer(), PinchRecognizer(), MyRecognizer()])
for await gesture in engine.events(from: source) {
    // map gesture → your action
}
```

## License

TBD (intended open source).
