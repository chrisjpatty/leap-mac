import Foundation

/// A keyboard modifier for keystroke actions.
public enum Modifier: String, Sendable, Codable, CaseIterable {
    case command, option, control, shift
}

/// What a gesture does. A flat, JSON-friendly shape so config files read cleanly:
///
///   { "type": "keystroke", "key": "right", "modifiers": ["command"] }
///   { "type": "shell", "command": "open -a Safari" }
///   { "type": "shortcut", "name": "Start Focus" }
public struct Action: Sendable, Codable, Equatable {
    public enum Kind: String, Sendable, Codable, CaseIterable, Identifiable {
        case keystroke   // synthesize a key combo
        case shell       // run a shell command
        case shortcut    // run a macOS Shortcut by name
        public var id: String { rawValue }
    }

    public var type: Kind

    // keystroke
    public var key: String?
    public var modifiers: [Modifier]?

    // shell
    public var command: String?

    // shortcut
    public var name: String?

    public init(type: Kind, key: String? = nil, modifiers: [Modifier]? = nil,
                command: String? = nil, name: String? = nil) {
        self.type = type
        self.key = key
        self.modifiers = modifiers
        self.command = command
        self.name = name
    }

    public static func keystroke(_ key: String, _ modifiers: [Modifier] = []) -> Action {
        Action(type: .keystroke, key: key, modifiers: modifiers)
    }
    public static func shell(_ command: String) -> Action {
        Action(type: .shell, command: command)
    }
    public static func shortcut(_ name: String) -> Action {
        Action(type: .shortcut, name: name)
    }
}

extension Action: CustomStringConvertible {
    public var description: String {
        switch type {
        case .keystroke:
            let mods = (modifiers ?? []).map(\.rawValue).joined(separator: "+")
            return "keystroke \(mods.isEmpty ? "" : mods + "+")\(key ?? "?")"
        case .shell:    return "shell `\(command ?? "?")`"
        case .shortcut: return "shortcut \"\(name ?? "?")\""
        }
    }
}

public enum ActionError: Error, CustomStringConvertible {
    case missingField(String)
    case unknownKey(String)
    case scriptFailed(String)

    public var description: String {
        switch self {
        case .missingField(let f): return "action is missing required field: \(f)"
        case .unknownKey(let k):   return "unknown key name: \(k)"
        case .scriptFailed(let m): return "keystroke failed: \(m)"
        }
    }
}
