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
public struct GestureBinding: Sendable, Codable, Equatable {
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
        GesturePattern(gesture: gesture, hand: hand, phase: phase).matches(event)
    }
}

/// A loadable set of bindings — the on-disk config format.
public struct BindingConfig: Sendable, Codable {
    public var bindings: [GestureBinding]

    public init(bindings: [GestureBinding]) { self.bindings = bindings }

    public static func load(from url: URL) throws -> BindingConfig {
        try JSONDecoder().decode(BindingConfig.self, from: Data(contentsOf: url))
    }

    public func jsonData() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try enc.encode(self)
    }

    /// A starter config: swipe between desktops, swipe up for Mission Control.
    /// Works out of the box on any Mac (Ctrl+←/→/↑ are the system Space shortcuts).
    public static let sample = BindingConfig(bindings: [
        GestureBinding(gesture: "swipe-left",  action: .keystroke("left",  [.control])), // previous desktop
        GestureBinding(gesture: "swipe-right", action: .keystroke("right", [.control])), // next desktop
        GestureBinding(gesture: "swipe-up",    action: .keystroke("up",    [.control])), // Mission Control
    ])
}
