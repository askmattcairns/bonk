import Foundation

/// One Project's part of a day: its rough time and its Entries in time order.
public struct ProjectGroup: Hashable, Sendable {
    public let time: ProjectTime
    public let entries: [Entry]

    public init(time: ProjectTime, entries: [Entry]) {
        self.time = time
        self.entries = entries
    }

    /// The Project's listed name, or the name as written if no Project answers to it.
    public var project: String { time.project }
}

/// The end-of-day look at one day: the Log grouped by Project with rough time
/// per Project, plus Away and Gap totals.
///
/// Built fresh from the data folder by `DataFolder.review(of:)`. Later sections
/// (the day's Hints, triage of the day's Thoughts) are added as further properties.
public struct Review: Sendable {
    public let day: Day
    /// The Log grouped by Project, most time first.
    public let projects: [ProjectGroup]
    /// Minutes the Mac was Away that day.
    public let awayMinutes: Int
    /// Work-hours minutes covered by neither an Entry nor Away, up to when the day
    /// was closed (or now, for today).
    public let gapMinutes: Int
    /// Whether an Entry closed the day.
    public let isClosed: Bool
    /// Project names in the day's Log that `projects.md` doesn't know, offered for adding.
    public let unknownProjects: [String]
    /// Lines in the day file that don't parse; they are kept untouched.
    public let unparsedLines: [UnparsedLine]
    /// The day's Hints: the user's commits that day in linked repos, by Project.
    public let hints: [ProjectHints]
    /// The day's Thoughts for triage: captured that day and still Kept, or
    /// triaged Done or Dropped that day, in `inbox.md` order.
    public let thoughts: [Thought]

    /// Minutes covered by Entries, all Projects together.
    public var trackedMinutes: Int { projects.map(\.time.minutes).reduce(0, +) }
}

extension DataFolder {
    /// The Review of `day`, read fresh from its day file and `projects.md`.
    public func review(of day: Day) throws -> Review {
        let log = try log(for: day)
        var away = Set<Int>()  // minutes since midnight; overlapping Away counts once
        for period in log.away { away.formUnion(period.start.minutes..<max(period.start.minutes, period.end.minutes)) }
        return Review(
            day: day,
            projects: try projectGroups(in: log),
            awayMinutes: away.count,
            gapMinutes: gapMinutes(on: day, in: log, away: away),
            isClosed: log.isClosed,
            unknownProjects: try unknownProjects(in: log),
            unparsedLines: log.unparsedLines,
            hints: try hints(on: day),
            thoughts: try reviewThoughts(of: day))
    }

    /// The Thoughts for `day`'s Review, in file order: those captured that day and
    /// still Kept, plus those triaged Done or Dropped that day.
    func reviewThoughts(of day: Day) throws -> [Thought] {
        try inbox().thoughts.filter { $0.day == day }
    }

    /// Hints for the whole of `day`, up to now.
    private func hints(on day: Day) throws -> [ProjectHints] {
        guard let start = date(of: day),
              let next = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        let end = min(next, clock())
        guard end > start else { return [] }
        return try hints(during: DateInterval(start: start, end: end))
    }

    /// Work-hours minutes of `day` covered by neither an Entry nor Away. Entries
    /// cover up to the last one; the Gap runs to the end of work hours, or earlier
    /// to when the day was closed or to now, for today. None on a day off.
    private func gapMinutes(on day: Day, in log: DayLog, away: Set<Int>) -> Int {
        guard isWorkingDay(day) else { return 0 }
        let hours = settings.workHours
        var end = hours.end.minutes
        if let closing = log.entries.first(where: \.closesDay) { end = min(end, closing.time.minutes) }
        let now = clock()
        if Day(now, in: calendar) == day { end = min(end, TimeOfDay(now, in: calendar).minutes) }
        let covered = max(hours.start.minutes, log.entries.last?.time.minutes ?? 0)
        guard end > covered else { return 0 }
        return (covered..<end).filter { !away.contains($0) }.count
    }
}
