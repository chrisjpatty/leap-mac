import Foundation

/// A snapshot of everything the tracker saw at one instant.
public struct TrackingFrame: Sendable, Hashable, Codable {
    /// Monotonically increasing frame id from the tracker.
    public var id: Int64
    /// Capture timestamp in microseconds (tracker clock).
    public var timestamp: Int64
    public var hands: [Hand]

    public init(id: Int64, timestamp: Int64, hands: [Hand]) {
        self.id = id
        self.timestamp = timestamp
        self.hands = hands
    }

    public var leftHand: Hand? { hands.first { $0.chirality == .left } }
    public var rightHand: Hand? { hands.first { $0.chirality == .right } }

    /// Timestamp in seconds, convenient for velocity/time math.
    public var time: TimeInterval { TimeInterval(timestamp) / 1_000_000 }
}
