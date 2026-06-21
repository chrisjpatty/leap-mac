import SwiftUI
import LeapBindings

struct SequenceEditorView: View {
    @ObservedObject var model: AppModel
    @Binding var sequence: GestureSequence

    private var isRecordingThis: Bool { model.recordingSequenceID == sequence.id }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                LabeledContent("Name") {
                    TextField("Name", text: $sequence.name).textFieldStyle(.roundedBorder)
                }
                Toggle("Enabled", isOn: $sequence.enabled)

                stepsSection
                Divider()
                actionSection
            }
            .padding(16)
        }
    }

    // MARK: steps

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Gesture sequence").font(.headline)
                Spacer()
                if isRecordingThis {
                    Button(role: .destructive) { model.stopRecording() } label: {
                        Label("Stop", systemImage: "stop.circle.fill")
                    }
                } else {
                    Button { model.startRecording(sequence.id) } label: {
                        Label("Record", systemImage: "record.circle")
                    }
                    .tint(.red)
                    Button { sequence.steps.append(GesturePattern(gesture: "swipe-right")) } label: {
                        Label("Add step", systemImage: "plus")
                    }
                }
            }
            .buttonStyle(.borderless)
            .disabled(model.isRecording && !isRecordingThis)

            if isRecordingThis {
                Label("Recording — perform your gestures; each becomes a step. Click Stop when done.",
                      systemImage: "record.circle.fill")
                    .font(.caption).foregroundStyle(.red)
            } else {
                Text("Perform these gestures in order to trigger the action.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            ForEach(sequence.steps.indices, id: \.self) { i in
                stepRow(index: i)
            }
            if sequence.steps.isEmpty {
                Text(isRecordingThis ? "Waiting for gestures…" : "No steps yet — Record or Add step.")
                    .font(.caption).foregroundStyle(.secondary).padding(.vertical, 4)
            }
        }
    }

    private func stepRow(index i: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: GestureCatalog.symbol(for: sequence.steps[i].gesture))
                .frame(width: 20)
            Text("\(i + 1).").foregroundStyle(.secondary).monospacedDigit()

            Picker("", selection: gestureBinding(i)) {
                ForEach(GestureCatalog.gestures, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().frame(width: 130)

            Picker("", selection: handBinding(i)) {
                ForEach(GestureCatalog.hands, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().frame(width: 80)

            if GestureCatalog.usesPhase(sequence.steps[i].gesture) {
                Picker("", selection: phaseBinding(i)) {
                    ForEach(GestureCatalog.phases, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().frame(width: 90)
            }

            if GestureCatalog.usesFingers(sequence.steps[i].gesture) {
                Picker("", selection: fingersBinding(i)) {
                    ForEach(GestureCatalog.fingerCounts, id: \.self) {
                        Text($0 == "any" ? "any" : "\($0)f").tag($0)
                    }
                }
                .labelsHidden().frame(width: 72)
            }

            Spacer()
            Button(role: .destructive) {
                sequence.steps.remove(at: i)
            } label: { Image(systemName: "trash") }
            .buttonStyle(.borderless)
            .disabled(sequence.steps.count <= 1)
        }
    }

    // MARK: action

    private var actionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Action").font(.headline)

            Picker("Type", selection: $sequence.action.type) {
                ForEach(Action.Kind.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            switch sequence.action.type {
            case .keystroke: keystrokeEditor
            case .shell:     shellEditor
            case .shortcut:  shortcutEditor
            }
        }
    }

    private var keystrokeEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent("Key") {
                TextField("e.g. right, f11, a, space", text: stringBinding(\.key))
                    .textFieldStyle(.roundedBorder).frame(width: 220)
            }
            HStack(spacing: 14) {
                ForEach(Modifier.allCases, id: \.self) { mod in
                    Toggle(mod.rawValue.capitalized, isOn: modifierBinding(mod))
                }
            }
            Text("Tip: ⌃← / ⌃→ switch desktops; ⌃↑ is Mission Control.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var shellEditor: some View {
        LabeledContent("Command") {
            TextField("e.g. open -a Safari", text: stringBinding(\.command))
                .textFieldStyle(.roundedBorder)
        }
    }

    private var shortcutEditor: some View {
        LabeledContent("Shortcut name") {
            TextField("exact Shortcuts.app name", text: stringBinding(\.name))
                .textFieldStyle(.roundedBorder).frame(width: 260)
        }
    }

    // MARK: bindings glue

    private func gestureBinding(_ i: Int) -> Binding<String> {
        Binding(get: { sequence.steps[i].gesture },
                set: { sequence.steps[i].gesture = $0 })
    }

    private func handBinding(_ i: Int) -> Binding<String> {
        Binding(get: { sequence.steps[i].hand ?? "any" },
                set: { sequence.steps[i].hand = ($0 == "any") ? nil : $0 })
    }

    private func phaseBinding(_ i: Int) -> Binding<String> {
        Binding(get: { sequence.steps[i].phase ?? "began" },
                set: { sequence.steps[i].phase = $0 })
    }

    private func fingersBinding(_ i: Int) -> Binding<String> {
        Binding(get: { sequence.steps[i].fingers.map(String.init) ?? "any" },
                set: { sequence.steps[i].fingers = ($0 == "any") ? nil : Int($0) })
    }

    private func stringBinding(_ key: WritableKeyPath<Action, String?>) -> Binding<String> {
        Binding(get: { sequence.action[keyPath: key] ?? "" },
                set: { sequence.action[keyPath: key] = $0.isEmpty ? nil : $0 })
    }

    private func modifierBinding(_ mod: Modifier) -> Binding<Bool> {
        Binding(
            get: { (sequence.action.modifiers ?? []).contains(mod) },
            set: { on in
                var set = Set(sequence.action.modifiers ?? [])
                if on { set.insert(mod) } else { set.remove(mod) }
                sequence.action.modifiers = set.isEmpty ? nil
                    : Modifier.allCases.filter { set.contains($0) }
            })
    }
}
