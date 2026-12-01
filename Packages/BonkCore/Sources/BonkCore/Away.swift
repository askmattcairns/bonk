import Foundation

/// Where BonkCore learns when the Mac was in use. The app's adapter turns lock and
/// unlock, sleep and wake, and input idle time into inactive stretches; tests use a fake.
///
/// A stretch is reported whatever its length: BonkCore decides whether it is long
/// enough to count as Away (`Settings.awayThreshold`).
public protocol ActivityProvider: AnyObject, Sendable {
    /// When the Mac went inactive (locked, asleep or idle), while it still is; nil while it's in use.
    var inactiveSince: Date? { get }

    /// Starts watching. `ended` is called with each inactive stretch as soon as it ends.
    func start(ended: @escaping @Sendable (DateInterval) -> Void)
}

/// Time the Mac was locked or idle for at least the Away threshold.
/// Written `- HH:MM–HH:MM away` in the day file it ended on. Away the user chose
/// to log as part of the next Entry is kept, marked `- HH:MM–HH:MM away (logged)`.
public struct AwayPeriod: Hashable, Sendable, CustomStringConvertible {
    /// What marks a logged Away line.
    static let loggedMark = " (logged)"

    public let start: TimeOfDay
    public let end: TimeOfDay
    /// The user logged it as part of the next Entry: it counts as that Entry's time, not Away.
    public let isLogged: Bool

    public init(start: TimeOfDay, end: TimeOfDay, isLogged: Bool = false) {
        self.start = start
        self.end = end
        self.isLogged = isLogged
    }

    public var minutes: Int { max(0, end.minutes - start.minutes) }

    /// `HH:MM–HH:MM away`, plus ` (logged)` if it was logged.
    public var description: String { "\(start)–\(end) away" + (isLogged ? Self.loggedMark : "") }

    /// The Away period's line in a day file.
    var line: String { "- \(description)" }
}

/// What the next Entry looks back over, for the Bonk panel: "since 11:00 you were…".
public struct SinceLastEntry: Hashable, Sendable {
    /// Where the next Entry's coverage starts: today's last Entry, or where the
    /// first Entry of the day starts (see `DataFolder.timeByProject()`). On a day
    /// off with no known first activity the first Entry covers nothing, so it is now.
    public let since: TimeOfDay
    /// The Away periods since then (not logged). The Entry leaves them out unless the user logs them.
    public let away: [AwayPeriod]
    /// The Gap: minutes since `since` that are not Away. The Entry covers it by default.
    public let gapMinutes: Int

    public init(since: TimeOfDay, away: [AwayPeriod], gapMinutes: Int) {
        self.since = since
        self.away = away
        self.gapMinutes = gapMinutes
    }
}

extension DataFolder {
    /// The Away periods and Gap since today's last Entry, up to now.
    public func sinceLastEntry() throws -> SinceLastEntry {
        let log = try today()
        let now = TimeOfDay(clock(), in: calendar)
        let since = coverageStart(of: log) ?? now
        let away = log.away.filter { $0.end > since }
        return SinceLastEntry(
            since: since, away: away,
            gapMinutes: activeMinutes(from: since.minutes, to: now.minutes, away: away))
    }

    /// Where the next Entry's coverage starts: the log's last Entry, or where its
    /// first Entry starts if there's none yet; nil if the next Entry covers nothing.
    func coverageStart(of log: DayLog) -> TimeOfDay? {
        log.entries.last?.time ?? firstEntryStart(in: log)
    }

    /// Where the first Entry of the log's day starts covering. On a working day:
    /// the work-hours start or the first activity, whichever is later. On a day
    /// off: the first activity; nil if that isn't known, so the first Entry covers nothing.
    func firstEntryStart(in log: DayLog) -> TimeOfDay? {
        guard isWorkingDay(log.day) else { return log.firstActivity }
        return max(settings.workHours.start, log.firstActivity ?? settings.workHours.start)
    }

    /// Records an inactive stretch as Away in the day file of the day it ended,
    /// if it lasted at least the Away threshold. A stretch that began on an earlier
    /// day is recorded from midnight.
    ///
    /// - Returns: the Away period written, or nil if the stretch was too short.
    @discardableResult
    public func recordAway(_ stretch: DateInterval) throws -> AwayPeriod? {
        guard stretch.duration >= settings.awayThreshold else { return nil }
        let day = Day(stretch.end, in: calendar)
        let start = max(stretch.start, calendar.startOfDay(for: stretch.end))
        let period = AwayPeriod(start: TimeOfDay(start, in: calendar), end: TimeOfDay(stretch.end, in: calendar))
        guard period.minutes > 0 else { return nil }
        try file(day.fileName).append(period.line)
        return period
    }
}
