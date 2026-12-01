import AppKit
import BonkCore
import CoreGraphics

/// The Mac's activity for BonkCore: turns screen lock and unlock, sleep and wake,
/// and input idle time into inactive stretches. BonkCore decides which stretches
/// are long enough to be Away.
///
/// Lock and unlock come from the `com.apple.screenIsLocked` / `screenIsUnlocked`
/// distributed notifications; idle time is polled from `CGEventSource`.
final class MacActivity: ActivityProvider, @unchecked Sendable {
    /// Idle time without input after which the Mac counts as inactive. The stretch
    /// starts at the last input, so this only sets how soon idling is noticed.
    private static let idleAfter: TimeInterval = 60
    private static let pollInterval: TimeInterval = 30

    private let lock = NSLock()
    private var since: Date?
    /// Inactive because the screen is locked or the Mac asleep, not just idle.
    private var isLocked = false
    private var ended: (@Sendable (DateInterval) -> Void)?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var timer: Timer?

    var inactiveSince: Date? { lock.withLock { since } }

    /// Call on the main thread; `ended` is called on the main thread.
    func start(ended: @escaping @Sendable (DateInterval) -> Void) {
        lock.withLock { self.ended = ended }
        let distributed = DistributedNotificationCenter.default()
        let workspace = NSWorkspace.shared.notificationCenter
        observe(distributed, "com.apple.screenIsLocked") { $0.leave(locked: true) }
        observe(distributed, "com.apple.screenIsUnlocked") { $0.comeBack(at: Date()) }
        observe(workspace, NSWorkspace.willSleepNotification.rawValue) { $0.leave(locked: true) }
        observe(workspace, NSWorkspace.didWakeNotification.rawValue) { activity in
            // Waking to a locked screen isn't coming back; the unlock is.
            if !Self.isScreenLocked() { activity.comeBack(at: Date()) }
        }
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in self?.pollIdle() }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ handle: @escaping @Sendable (MacActivity) -> Void) {
        let token = center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
            if let self { handle(self) }
        }
        observers.append((center, token))
    }

    private func leave(locked: Bool) {
        lock.withLock {
            if since == nil { since = Date() }
            if locked { isLocked = true }
        }
    }

    private func comeBack(at end: Date) {
        let report: (DateInterval, (@Sendable (DateInterval) -> Void)?)? = lock.withLock {
            defer {
                since = nil
                isLocked = false
            }
            guard let since, end > since else { return nil }
            return (DateInterval(start: since, end: end), ended)
        }
        if let (stretch, ended) = report { ended?(stretch) }
    }

    private func pollIdle() {
        let idle = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let now = Date()
        let (isInactive, isLocked) = lock.withLock { (since != nil, self.isLocked) }
        guard !isLocked else { return }
        if !isInactive, idle >= Self.idleAfter {
            lock.withLock { since = now.addingTimeInterval(-idle) }
        } else if isInactive, idle < Self.idleAfter {
            // Input came back at the last event.
            comeBack(at: now.addingTimeInterval(-idle))
        }
    }

    private static func isScreenLocked() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    deinit {
        for (center, token) in observers { center.removeObserver(token) }
        timer?.invalidate()
    }
}
