import Foundation
import LeapCore
import LeapGestures
import LeapDriver
import LeapBindings

// Maps live Leap gestures to macOS actions from a JSON config.
//   leap-bind                       → use ~/Library/Application Support/LeapMac/bindings.json
//   leap-bind --config path.json    → use a specific config
//   leap-bind --dry-run             → print what WOULD run, perform nothing
//   leap-bind --seconds 20          → auto-stop (otherwise Ctrl-C)

let args = CommandLine.arguments
let dryRun = args.contains("--dry-run")
func optValue(_ name: String) -> String? {
    args.firstIndex(of: name).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
}
let seconds = optValue("--seconds").flatMap(Double.init)

// Isolate keystroke delivery from the gesture pipeline: print real trust status
// and fire Ctrl+→ then Ctrl+← so you can watch your desktops switch (no device).
if args.contains("--diagnose") {
    print("""
    Keystrokes are delivered via System Events (honored for Spaces switching,
    unlike raw CGEvent). macOS will ask once to allow controlling System Events —
    approve it. Sending Ctrl+→ then Ctrl+← in 3s; watch your desktops slide over
    and back…
    """)
    try? await Task.sleep(for: .seconds(3))
    let runner = ActionRunner()
    do {
        try runner.run(.keystroke("right", [.control]))
        try? await Task.sleep(for: .seconds(1))
        try runner.run(.keystroke("left", [.control]))
        print("Done. Desktops switched? You're set — run leap-bind and swipe.")
    } catch {
        print("Error:", error)
    }
    exit(0)
}

let configURL: URL = optValue("--config").map { URL(fileURLWithPath: $0) }
    ?? FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/LeapMac/bindings.json")

// Load the config, or seed a starter one on first run.
let config: BindingConfig
if FileManager.default.fileExists(atPath: configURL.path) {
    config = try BindingConfig.load(from: configURL)
    print("Loaded \(config.bindings.count) binding(s) from \(configURL.path)\n")
} else {
    try FileManager.default.createDirectory(
        at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try BindingConfig.sample.jsonData().write(to: configURL)
    config = .sample
    print("""
    No config found — wrote a starter config to:
      \(configURL.path)
    Edit it to taste, then re-run. Using the starter mappings for now.

    """)
}

for b in config.bindings {
    let scope = b.hand.map { " [\($0)]" } ?? ""
    print("  • \(b.gesture)\(scope)  →  \(b.action)")
}
print("")

// Keystrokes go through System Events, which needs a one-time Automation approval.
if config.bindings.contains(where: { $0.action.type == .keystroke }), !dryRun {
    print("Keystrokes use System Events — approve the one-time \"control System Events\" prompt on first gesture.\n")
}

guard LeapCTrackingSource.isRuntimeInstalled else {
    FileHandle.standardError.write(Data("Ultraleap runtime not detected. Install it and retry.\n".utf8))
    exit(1)
}

let binder = GestureBinder(bindings: config.bindings, runner: ActionRunner(dryRun: dryRun))
let engine = GestureEngine()
let source = LeapCTrackingSource()

print(dryRun ? "DRY RUN — nothing will be performed.\n" : "Live. Gestures now drive your Mac.\n")
try await source.start()
if let seconds {
    Task { try? await Task.sleep(for: .seconds(seconds)); await source.stop() }
}

let stateTask = Task {
    for await state in source.states { print("• state:", state) }
}
defer { stateTask.cancel() }

for await frame in source.frames {
    for event in await engine.process(frame) {
        let outcomes = binder.handle(event)
        if outcomes.isEmpty {
            print("·", event.description, "(unbound)")
            continue
        }
        for o in outcomes {
            if let error = o.error {
                print("✗", event.description, "→", o.binding.action, "—", error)
            } else {
                print(dryRun ? "▷ would run" : "▶", event.description, "→", o.binding.action)
            }
        }
    }
}
print("Stopped.")
