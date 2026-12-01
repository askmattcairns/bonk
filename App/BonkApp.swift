import BonkCore
import SwiftUI

@main
struct BonkApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("Bonk", systemImage: "hammer") {
            Button("New Entry…") { delegate.capture.show() }
                .keyboardShortcut(" ", modifiers: [.control, .option])
            Button("Edit day") { delegate.editDay() }
            Divider()
            Text("Bonk \(DataFolder.version)")
            Button("Quit Bonk") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let capture = CapturePanelController { DataFolder(url: DataFolder.location()) }
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = HotKey { [capture] in capture.show() }
    }

    /// Opens today's day file in the default markdown editor.
    func editDay() {
        do {
            NSWorkspace.shared.open(try DataFolder(url: DataFolder.location()).todayFile())
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
