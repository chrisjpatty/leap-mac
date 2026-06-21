import Foundation
import LeapCore
import CLeapC

public enum LeapDriverError: Error, CustomStringConvertible {
    case runtimeNotInstalled
    case connectionFailed(String)

    public var description: String {
        switch self {
        case .runtimeNotInstalled:
            return "Ultraleap runtime not found — install the tracking software, then rebuild."
        case .connectionFailed(let why):
            return "Leap connection failed: \(why)"
        }
    }
}

/// A live `TrackingSource` backed by Ultraleap's LeapC.
///
/// Opens a connection to the local tracking service and runs LeapC's blocking
/// poll loop on a dedicated background thread, converting each tracking event
/// into a `TrackingFrame`. Safe to consume `frames`/`states` from any task.
public final class LeapCTrackingSource: TrackingSource, @unchecked Sendable {
    public let frames: AsyncStream<TrackingFrame>
    public let states: AsyncStream<TrackingState>
    private let framesContinuation: AsyncStream<TrackingFrame>.Continuation
    private let statesContinuation: AsyncStream<TrackingState>.Continuation

    private let lock = NSLock()
    private var connection: LEAP_CONNECTION?
    private var _running = false

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }; return body()
    }

    public init() {
        // Gestures want the freshest hand, not a backlog — keep only recent frames.
        (frames, framesContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(2))
        (states, statesContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(16))
    }

    /// True when libLeapC is present (Hyperion install location).
    public static var isRuntimeInstalled: Bool {
        FileManager.default.fileExists(atPath:
            "/Applications/Ultraleap Hand Tracking.app/Contents/LeapSDK/lib/libLeapC.dylib")
    }

    private var running: Bool {
        get { withLock { _running } }
        set { withLock { _running = newValue } }
    }

    public func start() async throws {
        statesContinuation.yield(.connecting)

        var handle: LEAP_CONNECTION?
        var rs = LeapCreateConnection(nil, &handle)
        guard rs == eLeapRS_Success, let handle else {
            let msg = "LeapCreateConnection -> \(rs)"
            statesContinuation.yield(.error(msg))
            throw LeapDriverError.connectionFailed(msg)
        }

        rs = LeapOpenConnection(handle)
        guard rs == eLeapRS_Success else {
            LeapDestroyConnection(handle)
            let msg = "LeapOpenConnection -> \(rs)"
            statesContinuation.yield(.error(msg))
            throw LeapDriverError.connectionFailed(msg)
        }

        withLock { connection = handle; _running = true }

        let thread = Thread { [weak self] in self?.pollLoop() }
        thread.name = "com.leapmac.poll"
        thread.stackSize = 1 << 20
        thread.start()
    }

    public func stop() async {
        // Signal the poll loop; it closes and destroys the connection on exit.
        running = false
        statesContinuation.yield(.disconnected)
        framesContinuation.finish()
        statesContinuation.finish()
    }

    private func pollLoop() {
        let handle = withLock { connection }
        guard let handle else { return }
        // Tear the connection down on this (synchronous) thread when we stop.
        defer {
            LeapCloseConnection(handle)
            LeapDestroyConnection(handle)
            withLock { connection = nil }
        }

        var msg = LEAP_CONNECTION_MESSAGE()
        while running {
            // Blocks up to 100ms; returns eLeapRS_Timeout when idle.
            let rs = LeapPollConnection(handle, 100, &msg)
            guard rs == eLeapRS_Success else { continue }

            let type = msg.type
            if type == eLeapEventType_Tracking {
                if let te = msg.tracking_event {
                    framesContinuation.yield(LeapConvert.frame(te.pointee))
                }
            } else if type == eLeapEventType_Device {
                statesContinuation.yield(.streaming(deviceName: "Leap Motion Controller"))
            } else if type == eLeapEventType_Connection {
                statesContinuation.yield(.connectedNoDevice)
            } else if type == eLeapEventType_DeviceLost || type == eLeapEventType_ConnectionLost {
                statesContinuation.yield(.connectedNoDevice)
            }
        }
    }
}
