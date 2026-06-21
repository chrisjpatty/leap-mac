import Foundation

public enum Chirality: String, Sendable, Codable {
    case left, right
}

public enum FingerType: Int, Sendable, Codable, CaseIterable {
    case thumb = 0, index, middle, ring, pinky
}

/// A single finger, simplified to the data most gestures need.
public struct Finger: Sendable, Hashable, Codable {
    public var type: FingerType
    public var tipPosition: Vector3
    public var direction: Vector3
    /// True when the finger is extended (straight) rather than curled.
    public var isExtended: Bool

    public init(type: FingerType, tipPosition: Vector3, direction: Vector3, isExtended: Bool) {
        self.type = type
        self.tipPosition = tipPosition
        self.direction = direction
        self.isExtended = isExtended
    }
}

/// A tracked hand at one instant in time.
public struct Hand: Sendable, Hashable, Codable, Identifiable {
    /// Stable per-hand id assigned by the tracker; persists across frames
    /// while the hand stays in view.
    public var id: Int32
    public var chirality: Chirality
    public var palmPosition: Vector3
    public var palmNormal: Vector3
    public var palmVelocity: Vector3
    public var direction: Vector3
    /// 0 = open hand, 1 = closed fist.
    public var grabStrength: Float
    /// 0 = no pinch, 1 = thumb & index fully pinched.
    public var pinchStrength: Float
    /// Confidence in this hand pose, 0...1.
    public var confidence: Float
    public var fingers: [Finger]

    public init(
        id: Int32,
        chirality: Chirality,
        palmPosition: Vector3,
        palmNormal: Vector3,
        palmVelocity: Vector3,
        direction: Vector3,
        grabStrength: Float,
        pinchStrength: Float,
        confidence: Float,
        fingers: [Finger]
    ) {
        self.id = id
        self.chirality = chirality
        self.palmPosition = palmPosition
        self.palmNormal = palmNormal
        self.palmVelocity = palmVelocity
        self.direction = direction
        self.grabStrength = grabStrength
        self.pinchStrength = pinchStrength
        self.confidence = confidence
        self.fingers = fingers
    }

    public func finger(_ type: FingerType) -> Finger? {
        fingers.first { $0.type == type }
    }

    /// Number of currently extended fingers (0...5).
    public var extendedFingerCount: Int {
        fingers.lazy.filter(\.isExtended).count
    }
}
