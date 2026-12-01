import BonkCore
import SwiftUI

@main
struct BonkApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        // While a Bonk is due, BonkStatusItem's due icon stands in for this menu.
        MenuBarExtra("Bonk", systemImage: "hammer", isInserted: notDue) {
            Button("New Entry…") { delegate.capture.show() }
                .keyboardShortcut(delegate.preferences.settings.hotKey.shortcut)
            Button("Edit day") { delegate.editDay() }
            SnoozeMenu(bonks: delegate.bonks)
            UnknownProjectsMenu(unknown: delegate.unknownProjects)
            Divider()
            Button("Settings…") { delegate.settingsWindow.show() }
                .keyboardShortcut(",")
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
    // Every DataFolder is built from the current Settings, so changes apply without a restart.
    let preferences = Preferences()
    private(set) lazy var capture = CapturePanelController { [preferences] in preferences.folder }
    private(set) lazy var bonks = Bonks(folder: { [preferences] in preferences.folder }) { [capture] in
        capture.show()
    }
    private(set) lazy var unknownProjects = UnknownProjects { [preferences] in preferences.folder }
    private(set) lazy var settingsWindow = SettingsWindowController(preferences: preferences)
    private var hotKey: HotKey?
    private var bonkStatusItem: BonkStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerHotKey()
        bonks.start()
        unknownProjects.start()
        bonkStatusItem = BonkStatusItem(bonks: bonks)
        preferences.applyLaunchAtLogin()
        preferences.onChange = { [weak self] old in self?.settingsChanged(from: old) }
    }

    private func settingsChanged(from old: BonkCore.Settings) {
        if preferences.settings.hotKey != old.hotKey { registerHotKey() }
        bonks.settingsChanged()
        unknownProjects.start() // re-watches, in case the data folder moved
    }

    private func registerHotKey() {
        hotKey = nil // unregister the old one first: they share an ID
        let combo = preferences.settings.hotKey
        hotKey = HotKey(keyCode: combo.keyCode, modifiers: combo.modifiers) { [capture] in capture.show() }
    }

    /// Opens today's day file in the default markdown editor.
    func editDay() {
        do {
            NSWorkspace.shared.open(try preferences.folder.todayFile())
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
