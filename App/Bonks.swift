import AppKit
import BonkCore
import Foundation
import UserNotifications

/// Watches the Bonk clock and delivers Bonks: a due state for the menu-bar icon
/// plus a user notification. Neither takes focus; the capture panel opens only
/// when one of them is clicked.
///
/// Snooze state lives here, in memory: it's a passing "not now" that shouldn't
/// survive a restart or reach the CLI. The due-time rules (work hours, interval,
/// Snooze) are BonkCore's `nextBonk(snoozedUntil:)`.
@MainActor
@Observable
final class Bonks {
    static let snoozeChoices = [15, 30, 60]

    /// A Bonk is due now and hasn't been answered or snoozed.
    private(set) var isDue = false
    /// When the running Snooze ends, if one is running.
    private(set) var snoozedUntil: Date?

    @ObservationIgnored private let folder: () -> DataFolder
    @ObservationIgnored private let answer: () -> Void
    @ObservationIgnored private let notifications = BonkNotifications()
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var timer: Timer?

    /// - Parameter answer: opens the capture panel.
    init(folder: @escaping () -> DataFolder, answer: @escaping () -> Void) {
        self.folder = folder
        self.answer = answer
    }

    func start() {
        notifications.start(
            onOpen: { [weak self] in self?.open() },
            onSnooze: { [weak self] minutes in self?.snooze(minutes: minutes) })
        watch()
        // Catches the clock reaching the due time and work hours starting or ending.
        let timer = Timer(timeInterval: 30, repeats: true) { _ in
            MainActor.assumeIsolated { [weak self] in self?.refresh() }
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { [weak self] in self?.refresh() }
        }
        refresh()
    }

    /// Settings changed: watch the data folder in case it moved, and recheck the
    /// due time against the new work hours and interval.
    func settingsChanged() {
        watch()
        refresh()
    }

    private func watch() {
        watcher?.stop()
        // Any Entry, from the panel, the CLI or an editor, changes a day file.
        watcher = FolderWatcher(url: folder().url) { [weak self] in self?.refresh() }
    }

    /// Answers the Bonk: opens the capture panel. The Entry it records resets the clock.
    func open() {
        answer()
    }

    func snooze(minutes: Int) {
        snoozedUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
        refresh()
    }

    /// Re-reads the data folder and updates the due state.
    func refresh() {
        let now = Date()
        if let snoozedUntil, snoozedUntil <= now { self.snoozedUntil = nil }
        let due = (try? folder().nextBonk(snoozedUntil: snoozedUntil)).flatMap { $0 } ?? .distantFuture
        let isDue = due <= now
        guard isDue != self.isDue else { return }
        self.isDue = isDue
        if isDue {
            notifications.post(isLastBonk: (try? folder().isLastBonkDue()) ?? false)
        } else {
            notifications.withdraw()
        }
    }
}

/// The Bonk user notification, with Snooze actions.
final class BonkNotifications: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private static let identifier = "bonk"
    private static let category = "bonk"
    private static let snoozePrefix = "snooze-"

    private var onOpen: @MainActor () -> Void = {}
    private var onSnooze: @MainActor (Int) -> Void = { _ in }

    @MainActor
    func start(onOpen: @escaping @MainActor () -> Void, onSnooze: @escaping @MainActor (Int) -> Void) {
        self.onOpen = onOpen
        self.onSnooze = onSnooze
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        // No `.foreground` option: snoozing from the notification never activates Bonk.
        let actions = Bonks.snoozeChoices.map {
            UNNotificationAction(identifier: "\(Self.snoozePrefix)\($0)", title: "Snooze \($0) min")
        }
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: actions, intentIdentifiers: [])
        ])
        center.requestAuthorization(options: [.alert]) { _, _ in }
    }

    func post(isLastBonk: Bool) {
        let content = UNMutableNotificationContent()
        content.title = isLastBonk ? "Last Bonk" : "Bonk"
        content.body = isLastBonk ? "What were you on? Answering closes the day." : "What have you been working on?"
        content.categoryIdentifier = Self.category
        let request = UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    func withdraw() {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let action = response.actionIdentifier
        await MainActor.run {
            if action.hasPrefix(Self.snoozePrefix), let minutes = Int(action.dropFirst(Self.snoozePrefix.count)) {
                onSnooze(minutes)
            } else if action == UNNotificationDefaultActionIdentifier {
                onOpen()
            }
        }
    }
}
