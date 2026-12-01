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
    /// Lock, sleep and idle, for Away.
    let activity = MacActivity()
    private(set) lazy var capture = CapturePanelController { [activity] in
        DataFolder(url: DataFolder.location(), activity: activity)
    }
    private(set) lazy var bonks = Bonks(folder: { [activity] in
        DataFolder(url: DataFolder.location(), activity: activity)
    }) { [capture] in
        capture.show()
    }
    private var hotKey: HotKey?
    private var bonkStatusItem: BonkStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = HotKey { [capture] in capture.show() }
        // Each inactive stretch is written as Away as soon as it ends, if long enough.
        activity.start { [weak self] stretch in
            Task { @MainActor in
                guard let self else { return }
                _ = try? DataFolder(url: DataFolder.location(), activity: self.activity).recordAway(stretch)
                self.bonks.refresh()
            }
        }
        bonks.start()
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
