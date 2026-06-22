import SwiftUI
import AppKit
import ApplicationServices
import LeapCore
import LeapGestures
import LeapDriver
import LeapBindings

/// Owns the live pipeline (device → gesture engine → sequence matcher → actions)
/// and all UI-observable state. Everything here runs on the main actor; the
/// frame stream is consumed here and gesture work is cheap per frame.
@MainActor
final class AppModel: ObservableObject {
    @Published var sequences: [GestureSequence] = []
    @Published var enabled = true
    @Published var stepTimeout: Double = 1.5

    @Published private(set) var connection: TrackingState = .disconnected
    @Published private(set) var liveHands: [HandSummary] = []
    @Published private(set) var log: [GestureLogEntry] = []
    @Published private(set) var lastFired: GestureLogEntry?
    @Published private(set) var lastActionError: String?

    /// Which sequence (if any) is currently capturing live gestures.
    @Published var recordingSequenceID: GestureSequence.ID?
    var isRecording: Bool { recordingSequenceID != nil }

    /// The on-screen gesture HUD.
    let hud = HUDModel()
    private lazy var overlay = OverlayController(hud: hud)

    /// Flash each recognized gesture.
    @Published var showGestureOverlay: Bool = (UserDefaults.standard.object(forKey: "showGestureOverlay") as? Bool) ?? true {
        didSet {
            UserDefaults.standard.set(showGestureOverlay, forKey: "showGestureOverlay")
            overlay.setEnabled(overlayActive)
        }
    }
    /// Flash the name when a full sequence fires.
    @Published var showSequenceOverlay: Bool = (UserDefaults.standard.object(forKey: "showSequenceOverlay") as? Bool) ?? true {
        didSet {
            UserDefaults.standard.set(showSequenceOverlay, forKey: "showSequenceOverlay")
            overlay.setEnabled(overlayActive)
        }
    }
    private var overlayActive: Bool { showGestureOverlay || showSequenceOverlay }

    private let source = LeapCTrackingSource()
    private let recognizers = GestureEngine.defaultRecognizers()
    private let matcher = SequenceMatcher()
    private let runner = ActionRunner()
    private var loop: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var lastHandsUI = 0.0

    var configURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/LeapMac/sequences.json")
    }

    var isStreaming: Bool {
        if case .streaming = connection { return true }
        return false
    }

    var statusText: String {
        switch connection {
        case .disconnected:       return "Disconnected"
        case .connecting:         return "Connecting…"
        case .connectedNoDevice:  return "No device"
        case .streaming(let d):   return "Connected — \(d)"
        case .error(let e):       return "Error: \(e)"
        }
    }

    init() {
        load()
        syncMatcher()
        overlay.setEnabled(overlayActive)
        start()
    }

    // MARK: persistence

    func load() {
        if let cfg = try? SequenceConfig.load(from: configURL) {
            sequences = cfg.sequences
            stepTimeout = cfg.stepTimeout
        } else {
            sequences = SequenceConfig.sample.sequences
        }
    }

    func save() {
        try? SequenceConfig(sequences: sequences, stepTimeout: stepTimeout).save(to: configURL)
    }

    private func syncMatcher() {
        matcher.sequences = sequences
        matcher.defaultStepTimeout = stepTimeout
        matcher.reset()
    }

    /// Call after any edit: keep the live matcher in sync now, persist shortly after.
    func sequencesChanged() {
        syncMatcher()
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1)) }
            catch { return } // superseded by a newer edit
            self?.save()
        }
    }

    // MARK: editing helpers

    func addSequence() -> GestureSequence.ID {
        let new = GestureSequence(name: "New gesture",
                                  steps: [GesturePattern(gesture: "swipe-right")],
                                  action: .keystroke("right", [.control]))
        sequences.append(new)
        sequencesChanged()
        return new.id
    }

    func delete(_ id: GestureSequence.ID) {
        if recordingSequenceID == id { recordingSequenceID = nil }
        sequences.removeAll { $0.id == id }
        sequencesChanged()
    }

    // MARK: live pipeline

    func start() {
        guard loop == nil else { return }
        loop = Task { await run() }
    }

    private func run() async {
        let states = Task { [weak self] in
            guard let self else { return }
            for await s in self.source.states { self.connection = s }
        }
        defer { states.cancel() }

        do { try await source.start() }
        catch { connection = .error("\(error)"); return }

        for await frame in source.frames {
            if frame.time - lastHandsUI > 0.066 {           // ~15 Hz UI refresh
                lastHandsUI = frame.time
                liveHands = frame.hands.map {
                    HandSummary(chirality: $0.chirality, grab: $0.grabStrength, pinch: $0.pinchStrength)
                }
            }
            let events = recognizers.flatMap { $0.process(frame) }
            for event in events {
                append(GestureLogEntry(text: event.description))
                if showGestureOverlay, let label = Self.hudLabel(event) { hud.show(label, isSequence: false) }
                if isRecording { recordStep(event); continue }
                if enabled { fire(matcher.process(event, now: frame.time)) }
            }
            if enabled, !isRecording { fire(matcher.flush(now: frame.time)) }
        }
    }

    private func fire(_ fired: [GestureSequence]) {
        for seq in fired {
            // Always confirm recognition first — independent of whether the action succeeds.
            if showSequenceOverlay { hud.show(seq.name, isSequence: true) }
            let entry = GestureLogEntry(text: "▶ \(seq.name)  ·  \(seq.action)", fired: true)
            lastFired = entry
            append(entry)
            do {
                try runner.run(seq.action)
                lastActionError = nil
            } catch {
                lastActionError = "\(seq.name): \(error)"
                append(GestureLogEntry(text: "   ✗ \(error)"))
            }
        }
    }

    var accessibilityTrusted: Bool { AXIsProcessTrusted() }

    /// Request both permissions keystroke actions need, outside a live gesture:
    /// Accessibility (to synthesize keys) and Automation (to drive System Events).
    func authorizeKeystrokes() {
        // Accessibility — prompts and adds LeapMac to the list (user toggles it on).
        let axTrusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)

        // Automation — probe triggers the "control System Events" prompt.
        var aeErr: NSDictionary?
        NSAppleScript(source: "tell application \"System Events\" to count processes")?
            .executeAndReturnError(&aeErr)
        let automationOK = (aeErr == nil)

        if axTrusted && automationOK {
            lastActionError = nil
            append(GestureLogEntry(text: "✓ keystroke control authorized"))
        } else {
            var needs: [String] = []
            if !axTrusted { needs.append("enable LeapMac in Accessibility") }
            if !automationOK { needs.append("allow controlling System Events") }
            let msg = "Needs: " + needs.joined(separator: " + ")
            lastActionError = msg
            append(GestureLogEntry(text: "⚠️ \(msg)"))
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: recording

    func startRecording(_ id: GestureSequence.ID) {
        if let idx = sequences.firstIndex(where: { $0.id == id }) { sequences[idx].steps.removeAll() }
        recordingSequenceID = id
    }

    func stopRecording() {
        recordingSequenceID = nil
        sequencesChanged()
    }

    private func recordStep(_ event: GestureEvent) {
        let d = GesturePattern.descriptor(event.kind)
        if d.phase == "ended" { return } // capture each gesture once, not its release
        guard let id = recordingSequenceID,
              let idx = sequences.firstIndex(where: { $0.id == id }) else { return }
        sequences[idx].steps.append(GesturePattern(gesture: d.name, fingers: event.fingerCount))
    }

    /// Friendly HUD label; nil for events we don't flash (gesture releases).
    static func hudLabel(_ event: GestureEvent) -> String? {
        switch event.kind {
        case .swipe(let dir):
            let f = (event.fingerCount.flatMap { $0 > 0 ? "\($0)-finger " : nil }) ?? ""
            return "\(f)swipe \(dir.rawValue)"
        case .pinch(.began):                return "pinch"
        case .grab(.began):                 return "grab"
        case .pinch(.ended), .grab(.ended): return nil
        }
    }

    private func append(_ entry: GestureLogEntry) {
        log.append(entry)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }
}
