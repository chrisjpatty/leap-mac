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

// Warn early if keystrokes can't be delivered.
if !dryRun, config.bindings.contains(where: { $0.action.type == .keystroke }),
   !ActionRunner.isAccessibilityTrusted {
    print("""
    ⚠️  Accessibility permission not granted — macOS will silently drop keystrokes.
       System Settings → Privacy & Security → Accessibility → enable this binary/terminal.

    """)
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
