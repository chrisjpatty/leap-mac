import Foundation
import LeapCore

public enum SwipeDirection: String, Sendable, Codable {
    case left, right, up, down
}

/// Continuous gestures (pinch, grab) report when they start and stop.
public enum GesturePhase: String, Sendable, Codable {
    case began, ended
}

/// A gesture the engine recognized. Consumers map these to actions; the
/// library itself never performs an action.
public struct GestureEvent: Sendable, Hashable, Codable {
    public enum Kind: Sendable, Hashable, Codable {
        case swipe(SwipeDirection)
        case pinch(GesturePhase)
        case grab(GesturePhase)
    }

    public var kind: Kind
    /// Which hand produced it.
    public var chirality: Chirality
    /// Palm position when the gesture fired (device mm coordinates).
    public var position: Vector3
    /// Tracker time, seconds.
    public var time: TimeInterval
    /// Extended non-thumb fingers (0–4) sampled for swipes; nil for pinch/grab.
    public var fingerCount: Int?

    public init(kind: Kind, chirality: Chirality, position: Vector3,
                time: TimeInterval, fingerCount: Int? = nil) {
        self.kind = kind
        self.chirality = chirality
        self.position = position
        self.time = time
        self.fingerCount = fingerCount
    }
}

extension GestureEvent: CustomStringConvertible {
    public var description: String {
        let what: String
        switch kind {
        case .swipe(let d):
            let f = (fingerCount.map { $0 > 0 ? "\($0)f-" : "" }) ?? ""
            what = "\(f)swipe-\(d.rawValue)"
        case .pinch(let p): what = "pinch-\(p.rawValue)"
        case .grab(let p):  what = "grab-\(p.rawValue)"
        }
        return "[\(chirality.rawValue)] \(what)"
    }
}
