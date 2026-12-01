import Foundation

/// Rough time spent on one Project in a day: the sum of what its Entries cover.
public struct ProjectTime: Hashable, Sendable {
    public let project: String
    /// Exact minutes covered by the Project's Entries.
    public let minutes: Int

    public init(project: String, minutes: Int) {
        self.project = project
        self.minutes = minutes
    }

    /// `minutes` rounded to the nearest 15 minutes, for display.
    public var roundedMinutes: Int {
        (minutes + 7) / 15 * 15
    }

    /// The rounded time, written like `45m`, `1h` or `2h 30m`.
    public var rounded: String {
        let hours = roundedMinutes / 60
        let rest = roundedMinutes % 60
        switch (hours, rest) {
        case (0, _): return "\(rest)m"
        case (_, 0): return "\(hours)h"
        default: return "\(hours)h \(rest)m"
        }
    }
}

extension DataFolder {
    /// Rough time per Project for today, most time first, keyed by the Project's listed name.
    ///
    /// Each Entry covers the time from the previous Entry up to its own time,
    /// less any Away in between (Away the user logged is no longer in the day file).
    /// The first Entry covers from the work-hours start or the first activity,
    /// whichever is later; a first Entry made before then covers nothing.
    /// Entries outside work hours count like any other.
    ///
    /// - Parameter firstActivity: when the Mac was first active today, if known.
    ///   This is the seam for the Away/activity provider; nil means unknown, and
    ///   the first Entry covers from the work-hours start.
    public func timeByProject(firstActivity: TimeOfDay? = nil) throws -> [ProjectTime] {
        try projectGroups(in: today(), firstActivity: firstActivity).map(\.time)
    }

    /// `log`'s Entries grouped by Project (Aliases and other casings count as their
    /// Project; unknown names stay as written), with what each group's Entries
    /// cover. Most time first; ties keep the order of first use.
    func projectGroups(in log: DayLog, firstActivity: TimeOfDay? = nil) throws -> [ProjectGroup] {
        var start = max(settings.workHours.start, firstActivity ?? settings.workHours.start).minutes
        var totals: [String: Int] = [:]
        var entries: [String: [Entry]] = [:]
        var order: [String] = []
        let list = try projects()
        for entry in log.entries {
            let end = entry.time.minutes
            let project = list.project(named: entry.project)?.name ?? entry.project
            if totals[project] == nil { order.append(project) }
            totals[project, default: 0] += activeMinutes(from: start, to: end, away: log.away)
            entries[project, default: []].append(entry)
            start = end
        }
        return order.enumerated()
            .sorted { (totals[$0.element]!, -$0.offset) > (totals[$1.element]!, -$1.offset) }
            .map { ProjectGroup(time: ProjectTime(project: $0.element, minutes: totals[$0.element]!),
                                entries: entries[$0.element]!) }
    }
}

/// Minutes from `start` to `end` (minutes since midnight) not inside an Away period.
func activeMinutes(from start: Int, to end: Int, away: [AwayPeriod]) -> Int {
    guard end > start else { return 0 }
    var active = end - start
    var counted = start  // Away periods may overlap; count each minute once.
    for period in away.sorted(by: { $0.start < $1.start }) {
        let from = max(period.start.minutes, counted)
        let to = min(period.end.minutes, end)
        if to > from {
            active -= to - from
            counted = to
        }
    }
    return active
}

extension TimeOfDay {
    /// Minutes since midnight.
    var minutes: Int { hour * 60 + minute }
}
