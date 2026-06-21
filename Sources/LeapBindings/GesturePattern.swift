import LeapCore
import LeapGestures

/// A matchable description of a single gesture — the shared building block of
/// both one-shot `Binding`s and multi-step sequence steps.
///
/// - `gesture`: "swipe-left/right/up/down", "pinch", or "grab".
/// - `hand`: "left" / "right", or nil for either hand.
/// - `phase` (pinch/grab only): "began" (default) or "ended".
public struct GesturePattern: Sendable, Codable, Equatable, Hashable {
    public var gesture: String
    public var hand: String?
    public var phase: String?
    /// Required extended-finger count for swipes; nil = any.
    public var fingers: Int?

    public init(gesture: String, hand: String? = nil, phase: String? = nil, fingers: Int? = nil) {
        self.gesture = gesture
        self.hand = hand
        self.phase = phase
        self.fingers = fingers
    }

    public func matches(_ event: GestureEvent) -> Bool {
        let d = GesturePattern.descriptor(event.kind)
        guard gesture.lowercased() == d.name else { return false }
        if let hand, hand.lowercased() != event.chirality.rawValue { return false }
        if let fingers, fingers != event.fingerCount { return false }
        if let eventPhase = d.phase {
            // Continuous gestures carry a phase; a pattern defaults to "began".
            return (phase?.lowercased() ?? "began") == eventPhase
        }
        return true
    }

    /// Canonical ("swipe-left", nil) / ("pinch", "began") descriptor for an event.
    public static func descriptor(_ kind: GestureEvent.Kind) -> (name: String, phase: String?) {
        switch kind {
        case .swipe(let dir): return ("swipe-\(dir.rawValue)", nil)
        case .pinch(let p):   return ("pinch", p.rawValue)
        case .grab(let p):    return ("grab", p.rawValue)
        }
    }

    /// Human-readable, e.g. "2-finger swipe-left (right hand)".
    public var label: String {
        var s = gesture
        if let fingers { s = "\(fingers)-finger \(s)" }
        if let phase, gesture == "pinch" || gesture == "grab" { s += " \(phase)" }
        if let hand { s += " (\(hand))" }
        return s
    }
}
