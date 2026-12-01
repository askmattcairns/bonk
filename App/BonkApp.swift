import BonkCore
import BonkGit
import SwiftUI

@main
struct BonkApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        // While a Bonk is due, BonkStatusItem's due icon stands in for this menu.
        MenuBarExtra("Bonk", systemImage: "brain.filled.head.profile",isInserted: notDue) {
            Button("New Entry…") { delegate.capture.show() }
                .keyboardShortcut(delegate.preferences.settings.hotKey.shortcut)
            Button("Edit day") { delegate.editDay() }
            Button("Close day…") { delegate.capture.show(closingDay: true) }
            Button("Review Today") { delegate.review(delegate.today) }
            ReviewDaysMenu(days: delegate.pastDays) { delegate.review($0) }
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
    /// Lock, sleep and idle, for Away.
    let activity = MacActivity()
    private(set) lazy var capture = CapturePanelController { [unowned self] in folder }
    private(set) lazy var bonks = Bonks(
        folder: { [unowned self] in folder },
        answer: { [unowned self] in
            // A Bonk due after work hours on a day still open is the Last Bonk: answering it closes the day.
            capture.show(closingDay: (try? folder.isLastBonkDue()) ?? false, bonk: true)
        },
        review: { [unowned self] in review(today) })
    private(set) lazy var reviewWindow = ReviewWindowController { [unowned self] in folder }
    private(set) lazy var unknownProjects = UnknownProjects { [preferences] in preferences.folder }
    private(set) lazy var settingsWindow = SettingsWindowController(preferences: preferences)
    private var hotKey: HotKey?
    private var bonkStatusItem: BonkStatusItem?

    /// The data folder for the current Settings, aware of Away still going on,
    /// reading Hints from linked repos with `git`.
    private var folder: DataFolder {
        let folder = preferences.folder
        return DataFolder(url: folder.url, settings: folder.settings, activity: activity, git: GitLog())
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerHotKey()
        // Each inactive stretch is written as Away as soon as it ends, if long enough.
        activity.start { [weak self] stretch in
            Task { @MainActor in
                guard let self else { return }
                _ = try? self.folder.recordAway(stretch)
                self.bonks.refresh()
            }
        }
        // The Review is offered (a notification to click) as soon as the day is closed.
        capture.onDayClosed = { [weak self] in self?.bonks.offerReview() }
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

    var today: Day { Day(Date(), in: folder.calendar) }

    /// Days before today with a Log, most recent first, for the Review menu.
    var pastDays: [Day] {
        let today = today
        return Array(((try? folder.loggedDays()) ?? []).filter { $0 < today }.prefix(14))
    }

    func review(_ day: Day) {
        reviewWindow.show(day)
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
