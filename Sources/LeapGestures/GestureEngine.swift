import Foundation
import LeapCore

/// A stateful detector that turns frames into gesture events. Implementations
/// keep their own history (e.g. previous pinch strength). Add your own to
/// extend the library without touching its internals.
public protocol GestureRecognizer: AnyObject {
    /// Inspect one frame, return any gestures recognized at this instant.
    func process(_ frame: TrackingFrame) -> [GestureEvent]
    /// Drop accumulated state (e.g. when tracking is lost).
    func reset()
}

/// Drives a set of recognizers over a frame stream and publishes the gestures.
public actor GestureEngine {
    private var recognizers: [any GestureRecognizer]

    public init(recognizers: [any GestureRecognizer] = GestureEngine.defaultRecognizers()) {
        self.recognizers = recognizers
    }

    /// A sensible starting set: directional swipes, pinch, and grab.
    public static func defaultRecognizers() -> [any GestureRecognizer] {
        [SwipeRecognizer(), PinchRecognizer(), GrabRecognizer()]
    }

    public func add(_ recognizer: any GestureRecognizer) {
        recognizers.append(recognizer)
    }

    public func reset() {
        for r in recognizers { r.reset() }
    }

    /// Process a single frame. Primary, fully synchronous entry point —
    /// trivial to unit-test by feeding hand-built frames.
    public func process(_ frame: TrackingFrame) -> [GestureEvent] {
        recognizers.flatMap { $0.process(frame) }
    }

    /// Convenience: subscribe to a source and stream out recognized gestures.
    public nonisolated func events(from source: some TrackingSource) -> AsyncStream<GestureEvent> {
        AsyncStream { continuation in
            let task = Task {
                for await frame in source.frames {
                    for event in await self.process(frame) {
                        continuation.yield(event)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
