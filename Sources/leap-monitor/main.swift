import Foundation
import LeapCore
import LeapGestures
import LeapDriver

// A tiny diagnostic that prints live tracking + recognized gestures.
//   leap-monitor                 → real device (needs the Ultraleap runtime)
//   leap-monitor --mock          → synthetic demo, no hardware needed
//   leap-monitor --seconds 8     → auto-stop after 8s (otherwise Ctrl-C)

let args = CommandLine.arguments
let useMock = args.contains("--mock")
let seconds: Double? = args.firstIndex(of: "--seconds").flatMap {
    args.indices.contains($0 + 1) ? Double(args[$0 + 1]) : nil
}
let engine = GestureEngine()

/// Single consumer of the frame stream: prints a ~1s tracking heartbeat and any
/// gestures the engine recognizes.
func monitor(_ source: some TrackingSource) async {
    let stateTask = Task {
        for await state in source.states { print("• state:", state) }
    }
    defer { stateTask.cancel() }

    var lastBeat = -1.0
    for await frame in source.frames {
        for event in await engine.process(frame) {
            print("  ✋ GESTURE:", event.description, "@", String(format: "%.2fs", event.time))
        }
        if frame.time - lastBeat >= 1.0 {
            lastBeat = frame.time
            let hands = frame.hands.map {
                "\($0.chirality.rawValue)(grab \(pct($0.grabStrength)) pinch \(pct($0.pinchStrength)))"
            }.joined(separator: ", ")
            print("· tracking:", frame.hands.isEmpty ? "no hands" : hands)
        }
    }
}

func pct(_ f: Float) -> String { "\(Int((f * 100).rounded()))%" }

if useMock {
    print("leap-monitor: mock mode — synthesizing a right swipe then a pinch.\n")
    let source = MockTrackingSource()
    try await source.start()
    Task {
        source.emit(demoFrame(time: 0.0, velocity: Vector3(900, 0, 0)))
        source.emit(demoFrame(time: 0.5, pinch: 0.95))
        source.emit(demoFrame(time: 0.9, pinch: 0.1))
        try? await Task.sleep(for: .milliseconds(200))
        await source.stop()
    }
    await monitor(source)
    print("\nDone.")
} else {
    guard LeapCTrackingSource.isRuntimeInstalled else {
        FileHandle.standardError.write(Data("""
        Ultraleap runtime not detected. Install the tracking software, then rebuild.
        Meanwhile try:  swift run leap-monitor --mock

        """.utf8))
        exit(1)
    }
    let source = LeapCTrackingSource()
    print("leap-monitor: connecting to device — wave / swipe / pinch your hand.",
          seconds.map { "(auto-stops in \(Int($0))s)" } ?? "(Ctrl-C to stop)")
    try await source.start()
    if let seconds {
        Task { try? await Task.sleep(for: .seconds(seconds)); await source.stop() }
    }
    await monitor(source)
    print("Stopped.")
}

// MARK: - demo helpers

func demoFrame(time: TimeInterval, velocity: Vector3 = .zero,
               grab: Float = 0, pinch: Float = 0) -> TrackingFrame {
    let hand = Hand(
        id: 1, chirality: .right,
        palmPosition: Vector3(0, 150, 0), palmNormal: Vector3(0, -1, 0),
        palmVelocity: velocity, direction: Vector3(0, 0, -1),
        grabStrength: grab, pinchStrength: pinch, confidence: 1, fingers: []
    )
    return TrackingFrame(id: 0, timestamp: Int64(time * 1_000_000), hands: [hand])
}
