import Foundation
import LeapCore
import LeapBindings

/// One line in the live activity feed.
struct GestureLogEntry: Identifiable, Equatable {
    let id = UUID()
    let text: String
    var fired: Bool = false
}

/// A hand's live grab/pinch state for the test panel.
struct HandSummary: Identifiable {
    let chirality: Chirality
    let grab: Float
    let pinch: Float
    var id: String { chirality.rawValue }
}

/// The fixed vocabulary the designer offers.
enum GestureCatalog {
    static let gestures = ["swipe-left", "swipe-right", "swipe-up", "swipe-down", "pinch", "grab"]
    static let hands = ["any", "left", "right"]
    static let phases = ["began", "ended"]
    static let fingerCounts = ["any", "1", "2", "3", "4"]
    static func usesPhase(_ gesture: String) -> Bool { gesture == "pinch" || gesture == "grab" }
    static func usesFingers(_ gesture: String) -> Bool { gesture.hasPrefix("swipe") }

    static func symbol(for gesture: String) -> String {
        switch gesture {
        case "swipe-left":  return "arrow.left"
        case "swipe-right": return "arrow.right"
        case "swipe-up":    return "arrow.up"
        case "swipe-down":  return "arrow.down"
        case "pinch":       return "hand.pinch"
        case "grab":        return "hand.raised.fill"
        default:            return "hand.wave"
        }
    }
}

extension Action.Kind {
    var label: String {
        switch self {
        case .keystroke: return "Keystroke"
        case .shell:     return "Shell command"
        case .shortcut:  return "Run Shortcut"
        }
    }
}
