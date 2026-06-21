import Foundation

/// Connection / device state reported by a tracking source.
public enum TrackingState: Sendable, Equatable {
    case disconnected
    case connecting
    /// Service connected but no device plugged in.
    case connectedNoDevice
    /// Streaming frames from a device. `deviceName` is e.g. "Leap Motion Controller".
    case streaming(deviceName: String)
    case error(String)
}

/// The single seam between hardware and the rest of the library.
///
/// Anything that can produce `TrackingFrame`s is a source: the real
/// `LeapCTrackingSource` (in the `LeapDriver` target, needs the Ultraleap
/// runtime) or a `MockTrackingSource` for tests, previews, and CI.
///
/// Consumers — including the whole gesture engine — depend only on this,
/// so they build and run on any Mac without the proprietary SDK or hardware.
public protocol TrackingSource: AnyObject, Sendable {
    /// Begins streaming. `frames` starts producing once tracking is live.
    func start() async throws

    /// Stops streaming and releases the device/connection.
    func stop() async

    /// An unending stream of frames while the source is running.
    var frames: AsyncStream<TrackingFrame> { get }

    /// Connection/device state changes over time.
    var states: AsyncStream<TrackingState> { get }
}
