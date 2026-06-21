import Foundation
import LeapCore
import LeapGestures

/// One gesture-to-action rule.
///
///   { "gesture": "swipe-left", "hand": "right",
///     "action": { "type": "keystroke", "key": "left", "modifiers": ["command"] } }
///
/// - `gesture`: "swipe-left/right/up/down", "pinch", or "grab".
/// - `hand`: "left" / "right", or omit for either hand.
/// - `phase`: for pinch/grab only — "began" (default) or "ended".
public struct Binding: Sendable, Codable, Equatable {
    public var gesture: String
    public var hand: String?
    public var phase: String?
    public var action: Action

    public init(gesture: String, hand: String? = nil, phase: String? = nil, action: Action) {
        self.gesture = gesture
        self.hand = hand
        self.phase = phase
        self.action = action
    }

    /// Does this rule fire for the given gesture event?
    public func matches(_ event: GestureEvent) -> Bool {
        let d = Binding.descriptor(event.kind)
        guard gesture.lowercased() == d.name else { return false }
        if let hand, hand.lowercased() != event.chirality.rawValue { return false }
        if let eventPhase = d.phase {
            // Continuous gestures carry a phase; default a rule to "began".
            return (phase?.lowercased() ?? "began") == eventPhase
        }
        return true
    }

    /// Canonical ("swipe-left", nil) / ("pinch", "began") descriptor for an event.
    public static func descriptor(_ kind: GestureEvent.Kind) -> (name: String, phase: String?) {
        switch kind {
        case .swipe(let d): return ("swipe-\(d.rawValue)", nil)
        case .pinch(let p): return ("pinch", p.rawValue)
        case .grab(let p):  return ("grab", p.rawValue)
        }
    }
}

/// A loadable set of bindings — the on-disk config format.
public struct BindingConfig: Sendable, Codable {
    public var bindings: [Binding]

    public init(bindings: [Binding]) { self.bindings = bindings }

    public static func load(from url: URL) throws -> BindingConfig {
        try JSONDecoder().decode(BindingConfig.self, from: Data(contentsOf: url))
    }

    public func jsonData() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try enc.encode(self)
    }

    /// A starter config demonstrating each action type.
    public static let sample = BindingConfig(bindings: [
        Binding(gesture: "swipe-right", action: .keystroke("right", [.control])), // next Space
        Binding(gesture: "swipe-left",  action: .keystroke("left",  [.control])), // prev Space
        Binding(gesture: "swipe-up",    action: .keystroke("up",    [.control])), // Mission Control
        Binding(gesture: "pinch", hand: "right", action: .shortcut("New Note")),
        Binding(gesture: "grab",  hand: "left",  action: .shell("osascript -e 'display notification \"grabbed\"'")),
    ])
}
