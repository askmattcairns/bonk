import BonkCore
import SwiftUI

@main
struct BonkApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        // While a Bonk is due, BonkStatusItem's due icon stands in for this menu.
        MenuBarExtra("Bonk", systemImage: "hammer", isInserted: notDue) {
            Button("New Entry…") { delegate.capture.show() }
                .keyboardShortcut(" ", modifiers: [.control, .option])
            Button("Edit day") { delegate.editDay() }
            SnoozeMenu(bonks: delegate.bonks)
            UnknownProjectsMenu(unknown: delegate.unknownProjects)
            Divider()
            Text("Bonk \(DataFolder.version)")
            Button("Quit Bonk") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }

    private var notDue: Binding<Bool> {
        Binding(get: { !delegate.bonks.isDue }, set: { _ in })
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let capture = CapturePanelController { DataFolder(url: DataFolder.location()) }
    private(set) lazy var bonks = Bonks(folder: { DataFolder(url: DataFolder.location()) }) { [capture] in
        capture.show()
    }
    let unknownProjects = UnknownProjects { DataFolder(url: DataFolder.location()) }
    private var hotKey: HotKey?
    private var bonkStatusItem: BonkStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = HotKey { [capture] in capture.show() }
        bonks.start()
        unknownProjects.start()
        bonkStatusItem = BonkStatusItem(bonks: bonks)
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
