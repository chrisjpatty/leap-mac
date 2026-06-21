import Foundation
import CoreGraphics
import ApplicationServices

/// Executes `Action`s on macOS. Keystrokes are synthesized with CoreGraphics
/// (requires Accessibility permission — see `isAccessibilityTrusted`); shell and
/// Shortcuts run as detached processes.
public struct ActionRunner: Sendable {
    /// When true, `run` validates but performs no side effects (great for testing
    /// mappings without granting Accessibility).
    public var dryRun: Bool

    public init(dryRun: Bool = false) { self.dryRun = dryRun }

    /// Whether this process may synthesize keystrokes. macOS gates CGEvent posting
    /// behind System Settings → Privacy & Security → Accessibility.
    public static var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

    public func run(_ action: Action) throws {
        switch action.type {
        case .keystroke: try postKeystroke(action)
        case .shell:     try runShell(action)
        case .shortcut:  try runShortcut(action)
        }
    }

    private func postKeystroke(_ action: Action) throws {
        guard let keyName = action.key?.lowercased(), !keyName.isEmpty else {
            throw ActionError.missingField("key")
        }
        guard let code = Self.keyCodes[keyName] else { throw ActionError.unknownKey(keyName) }

        var flags: CGEventFlags = []
        for m in action.modifiers ?? [] {
            switch m {
            case .command: flags.insert(.maskCommand)
            case .option:  flags.insert(.maskAlternate)
            case .control: flags.insert(.maskControl)
            case .shift:   flags.insert(.maskShift)
            }
        }
        if dryRun { return }

        let src = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)
        let up   = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func runShell(_ action: Action) throws {
        guard let command = action.command, !command.isEmpty else {
            throw ActionError.missingField("command")
        }
        if dryRun { return }
        try launch("/bin/zsh", ["-lc", command])
    }

    private func runShortcut(_ action: Action) throws {
        guard let name = action.name, !name.isEmpty else { throw ActionError.missingField("name") }
        if dryRun { return }
        try launch("/usr/bin/shortcuts", ["run", name])
    }

    /// Fire-and-forget; we don't block the gesture loop on action completion.
    private func launch(_ path: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try p.run()
    }

    /// macOS ANSI virtual key codes, by friendly name.
    static let keyCodes: [String: CGKeyCode] = {
        var k: [String: CGKeyCode] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8,
            "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
            "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
            "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25, "0": 29,
            "minus": 27, "equal": 24, "leftbracket": 33, "rightbracket": 30, "semicolon": 41,
            "quote": 39, "comma": 43, "period": 47, "slash": 44, "backslash": 42, "grave": 50,
            "return": 36, "tab": 48, "space": 49, "delete": 51, "escape": 53, "forwarddelete": 117,
            "left": 123, "right": 124, "down": 125, "up": 126,
            "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
            "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98,
            "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        ]
        // Common aliases.
        for (alias, real) in ["enter": "return", "esc": "escape", "backspace": "delete", "spacebar": "space"] {
            k[alias] = k[real]
        }
        return k
    }()
}
