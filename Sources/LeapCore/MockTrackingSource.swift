import Foundation

/// A `TrackingSource` you drive by hand — for unit tests, SwiftUI previews,
/// and developing the gesture engine without a device or the Ultraleap runtime.
///
/// Push frames with `emit(_:)`, or replay a recorded sequence with `replay(_:)`.
public final class MockTrackingSource: TrackingSource, @unchecked Sendable {
    public let frames: AsyncStream<TrackingFrame>
    public let states: AsyncStream<TrackingState>

    private let framesContinuation: AsyncStream<TrackingFrame>.Continuation
    private let statesContinuation: AsyncStream<TrackingState>.Continuation
    private let deviceName: String

    public init(deviceName: String = "Mock Leap Device") {
        self.deviceName = deviceName
        (frames, framesContinuation) = AsyncStream.makeStream()
        (states, statesContinuation) = AsyncStream.makeStream()
    }

    public func start() async throws {
        statesContinuation.yield(.connecting)
        statesContinuation.yield(.streaming(deviceName: deviceName))
    }

    public func stop() async {
        statesContinuation.yield(.disconnected)
        framesContinuation.finish()
        statesContinuation.finish()
    }

    /// Emit one frame to any consumer of `frames`.
    public func emit(_ frame: TrackingFrame) {
        framesContinuation.yield(frame)
    }

    /// Replay frames in order, pacing them by their own timestamps (or `hz`).
    public func replay(_ sequence: [TrackingFrame], hz: Double? = nil) async {
        for frame in sequence {
            emit(frame)
            if let hz {
                try? await Task.sleep(nanoseconds: UInt64(1_000_000_000 / hz))
            }
        }
    }
}
