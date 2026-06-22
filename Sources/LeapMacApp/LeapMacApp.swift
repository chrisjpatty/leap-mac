import SwiftUI
import AppKit

@main
struct LeapMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("LeapMac", systemImage: "hand.point.up.braille") {
            MenuBarContent(model: model)
        }

        Window("LeapMac", id: "designer") {
            DesignerView(model: model)
                .frame(minWidth: 860, minHeight: 580)
                .onAppear { NSApp.setActivationPolicy(.regular) }
        }
        .windowResizability(.contentMinSize)
    }
}

/// Menu-bar-only app by default; we flip to a regular app while the designer is open.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

struct MenuBarContent: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(model.statusText)
            .font(.caption)

        Toggle("Gestures enabled", isOn: $model.enabled)
        Toggle("Overlay: gestures", isOn: $model.showGestureOverlay)
        Toggle("Overlay: sequences", isOn: $model.showSequenceOverlay)

        if let last = model.lastFired {
            Text("Last: \(last.text)").font(.caption).foregroundStyle(.secondary)
        }
        if let err = model.lastActionError {
            Text("⚠️ \(err)").font(.caption).foregroundStyle(.red)
        }

        Divider()

        Button("Authorize keystroke control…") { model.authorizeKeystrokes() }
        Button("Open Accessibility Settings…") { model.openAccessibilitySettings() }

        Button("Open Designer…") {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "designer")
        }
        .keyboardShortcut("d")

        Divider()

        Button("Quit LeapMac") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
