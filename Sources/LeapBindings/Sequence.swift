import Foundation

/// A named chain of gestures that triggers an action. A single-gesture shortcut
/// is just a sequence with one step.
public struct GestureSequence: Sendable, Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var steps: [GesturePattern]
    public var action: Action
    public var enabled: Bool
    /// Max seconds allowed between consecutive steps; nil → matcher default.
    public var stepTimeout: Double?

    public init(id: UUID = UUID(), name: String, steps: [GesturePattern],
                action: Action, enabled: Bool = true, stepTimeout: Double? = nil) {
        self.id = id
        self.name = name
        self.steps = steps
        self.action = action
        self.enabled = enabled
        self.stepTimeout = stepTimeout
    }

    /// "swipe-left → pinch → swipe-right"
    public var stepsLabel: String {
        steps.map(\.label).joined(separator: " → ")
    }
}

/// The on-disk format for the app's sequences.
public struct SequenceConfig: Sendable, Codable {
    public var sequences: [GestureSequence]
    /// Default seconds between steps for sequences that don't override it.
    public var stepTimeout: Double

    public init(sequences: [GestureSequence] = [], stepTimeout: Double = 1.5) {
        self.sequences = sequences
        self.stepTimeout = stepTimeout
    }

    public static func load(from url: URL) throws -> SequenceConfig {
        try JSONDecoder().decode(SequenceConfig.self, from: Data(contentsOf: url))
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try enc.encode(self).write(to: url)
    }

    /// Starter content: single swipes for desktops, plus a chained example.
    public static let sample = SequenceConfig(sequences: [
        GestureSequence(name: "Next desktop", steps: [GesturePattern(gesture: "swipe-right")],
                        action: .keystroke("right", [.control])),
        GestureSequence(name: "Previous desktop", steps: [GesturePattern(gesture: "swipe-left")],
                        action: .keystroke("left", [.control])),
        GestureSequence(name: "Mission Control", steps: [GesturePattern(gesture: "swipe-up")],
                        action: .keystroke("up", [.control])),
        GestureSequence(name: "Lock screen (swipe down, then grab)",
                        steps: [GesturePattern(gesture: "swipe-down"), GesturePattern(gesture: "grab")],
                        action: .keystroke("q", [.control, .command])),
    ])
}
