import SwiftUI
import LeapBindings

struct DesignerView: View {
    @ObservedObject var model: AppModel
    @State private var selection: GestureSequence.ID?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 0) {
                sequenceList
                    .frame(width: 250)
                Divider()
                detail
            }
            Divider()
            LiveFeedView(model: model)
                .frame(height: 160)
        }
        .onChange(of: model.sequences) { model.sequencesChanged() }
    }

    private var header: some View {
        HStack {
            Image(systemName: model.isStreaming ? "dot.radiowaves.left.and.right" : "exclamationmark.triangle")
                .foregroundStyle(model.isStreaming ? .green : .orange)
            Text(model.statusText).font(.headline)
            Spacer()
            Toggle("Gesture HUD", isOn: $model.showGestureOverlay)
                .toggleStyle(.switch)
            Toggle("Sequence HUD", isOn: $model.showSequenceOverlay)
                .toggleStyle(.switch)
            Toggle("Enabled", isOn: $model.enabled)
                .toggleStyle(.switch)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private var sequenceList: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach(model.sequences) { seq in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(seq.name).fontWeight(.medium)
                            Spacer()
                            if !seq.enabled { Image(systemName: "pause.circle").foregroundStyle(.secondary) }
                        }
                        Text(seq.stepsLabel)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .tag(seq.id)
                }
                .onMove { from, to in
                    model.sequences.move(fromOffsets: from, toOffset: to)
                }
            }
            Divider()
            HStack {
                Button { selection = model.addSequence() } label: { Image(systemName: "plus") }
                Button {
                    if let selection { model.delete(selection); self.selection = nil }
                } label: { Image(systemName: "minus") }
                .disabled(selection == nil)
                Spacer()
                Text("drag to set priority").font(.caption2).foregroundStyle(.tertiary)
            }
            .buttonStyle(.borderless)
            .padding(6)
        }
    }

    @ViewBuilder private var detail: some View {
        if let id = selection, let idx = model.sequences.firstIndex(where: { $0.id == id }) {
            SequenceEditorView(model: model, sequence: Binding(
                get: { model.sequences[idx] },
                set: { model.sequences[idx] = $0 }))
                .id(id)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "hand.point.up.braille").font(.system(size: 40)).foregroundStyle(.secondary)
                Text("Select a gesture, or add one with +").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Live activity feed for testing: shows incoming gestures and flashes on a fire.
struct LiveFeedView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Live test").font(.headline)
                Spacer()
                ForEach(model.liveHands) { hand in
                    Label("\(hand.chirality.rawValue)  ✊\(pct(hand.grab))  🤏\(pct(hand.pinch))",
                          systemImage: "hand.raised")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(model.log) { entry in
                            Text(entry.text)
                                .font(.caption.monospaced())
                                .foregroundStyle(entry.fired ? Color.accentColor : .secondary)
                                .id(entry.id)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: model.log) {
                    if let last = model.log.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }

    private func pct(_ f: Float) -> String { String(format: "%2d%%", Int((f * 100).rounded())) }
}
