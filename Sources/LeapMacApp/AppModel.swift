import SwiftUI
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
            try? await Task.sleep(for: .seconds(1))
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
                if enabled { fire(matcher.process(event, now: frame.time)) }
            }
            if enabled { fire(matcher.flush(now: frame.time)) }
        }
    }

    private func fire(_ fired: [GestureSequence]) {
        for seq in fired {
            do { try runner.run(seq.action) }
            catch { append(GestureLogEntry(text: "✗ \(seq.name): \(error)")) ; continue }
            let entry = GestureLogEntry(text: "▶ \(seq.name)  ·  \(seq.action)", fired: true)
            lastFired = entry
            append(entry)
        }
    }

    private func append(_ entry: GestureLogEntry) {
        log.append(entry)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }
}
