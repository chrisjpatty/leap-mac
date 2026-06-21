import SwiftUI
import AppKit

/// Holds the transient text shown by the on-screen overlay.
@MainActor
final class HUDModel: ObservableObject {
    struct Item: Equatable {
        let id = UUID()
        let text: String
        let isSequence: Bool
    }

    @Published var item: Item?
    private var clearTask: Task<Void, Never>?

    /// Flash `text`, then fade out. Sequence names linger a touch longer.
    func show(_ text: String, isSequence: Bool) {
        item = Item(text: text, isSequence: isSequence)
        clearTask?.cancel()
        let hold = isSequence ? 1.6 : 1.0
        clearTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(hold)) }
            catch { return } // replaced by a newer item — don't clear it
            self?.item = nil
        }
    }
}

private struct HUDView: View {
    @ObservedObject var hud: HUDModel

    var body: some View {
        VStack {
            Spacer()
            if let item = hud.item {
                chip(item)
                    .id(item.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 72)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hud.item)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func chip(_ item: HUDModel.Item) -> some View {
        HStack(spacing: 8) {
            Image(systemName: item.isSequence ? "checkmark.seal.fill" : "hand.wave.fill")
                .foregroundStyle(item.isSequence ? Color.accentColor : .secondary)
            Text(item.text)
                .font(item.isSequence ? .title2.weight(.semibold) : .title3)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(item.isSequence ? Color.accentColor.opacity(0.7) : .clear, lineWidth: 2))
        .shadow(radius: 10, y: 3)
    }
}

/// Owns a borderless, click-through, all-spaces window that hosts the HUD.
@MainActor
final class OverlayController {
    private let hud: HUDModel
    private var window: NSWindow?

    init(hud: HUDModel) { self.hud = hud }

    func setEnabled(_ on: Bool) {
        if on {
            makeWindowIfNeeded()
            reposition()
            window?.orderFrontRegardless()
        } else {
            window?.orderOut(nil)
        }
    }

    private func makeWindowIfNeeded() {
        guard window == nil else { return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 220),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.level = .statusBar
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let host = NSHostingView(rootView: HUDView(hud: hud))
        host.frame = NSRect(origin: .zero, size: w.frame.size)
        host.autoresizingMask = [.width, .height]
        w.contentView = host
        window = w
    }

    private func reposition() {
        guard let window, let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.minY))
    }
}
