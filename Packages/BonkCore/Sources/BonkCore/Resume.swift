import Foundation

/// An Entry together with the day it was made on.
public struct ResumeEntry: Hashable, Sendable {
    public let day: Day
    public let entry: Entry

    public init(day: Day, entry: Entry) {
        self.day = day
        self.entry = entry
    }
}

/// One recently active Project in the Resume: where you were on it.
public struct ResumeProject: Hashable, Sendable {
    /// The Project's listed name, or the name as written if no Project answers to it.
    public let project: String
    /// The Project's most recent Entry.
    public let lastEntry: ResumeEntry
    /// The Project's Kept Thoughts, in Inbox order.
    public let thoughts: [Thought]
}

/// The "where was I" card: shown in the first Bonk of the day and after a long break.
public struct Resume: Sendable {
    /// The most recent Entry, today or on an earlier day; nil if there are none.
    public let lastEntry: ResumeEntry?
    /// Each Project with an Entry today or in the previous 5 working days, most recently used first.
    public let projects: [ResumeProject]
}

/// A copyable summary of the previous working day's Log, offered in the Resume.
public struct Standup: Hashable, Sendable {
    /// The day it summarises.
    public let day: Day
    /// Markdown, ready to paste.
    public let text: String
}

extension DataFolder {
    /// How many working days before today the Resume looks back over.
    static let resumeWorkingDays = 5

    /// The Resume for now, read fresh from the data folder.
    public func resume() throws -> Resume {
        let list = try projects()
        let start = workingDay(Self.resumeWorkingDays, before: Day(clock(), in: calendar))
        var lastEntry: ResumeEntry?
        var projects: [(name: String, lastEntry: ResumeEntry)] = []
        for day in try loggedDays() {
            let entries = try log(for: day).entries.reversed()
            if lastEntry == nil, let entry = entries.first { lastEntry = ResumeEntry(day: day, entry: entry) }
            guard let start, day >= start else { continue }
            for entry in entries {
                let name = list.project(named: entry.project)?.name ?? entry.project
                if !projects.contains(where: { $0.name == name }) {
                    projects.append((name, ResumeEntry(day: day, entry: entry)))
                }
            }
        }
        let kept = try inbox().kept
        return Resume(lastEntry: lastEntry, projects: projects.map { project in
            ResumeProject(project: project.name, lastEntry: project.lastEntry, thoughts: kept.filter {
                guard let thought = $0.project else { return false }
                return (list.project(named: thought)?.name ?? thought) == project.name
            })
        })
    }

    /// Whether a Bonk now should show the Resume: there's no Entry today yet (the
    /// first Bonk of the day), or a single Away period since today's last Entry,
    /// recorded or still going on, lasted at least the long-break threshold.
    public func isResumeDue() throws -> Bool {
        let log = try today()
        guard let last = log.entries.last else { return true }
        let away = log.away + [ongoingAway()].compactMap { $0 }
        return away.contains {
            $0.end > last.time && TimeInterval($0.minutes * 60) >= settings.longBreakThreshold
        }
    }

    /// The Standup: a markdown summary of the previous working day's Log (on a
    /// Monday, Friday's), grouped by Project with rough time, most time first.
    /// Each Project lists its Entries' texts once each, leaving out blank ones.
    public func standup() throws -> Standup {
        let today = Day(clock(), in: calendar)
        let day = workingDay(1, before: today) ?? previousDay(before: today)
        let review = try review(of: day)
        var text = "**\(weekdayName(of: day)) \(day)**\n\n"
        if review.projects.isEmpty { text += "No Entries.\n" }
        for group in review.projects {
            text += "- **\(group.project)** (\(group.time.rounded))\n"
            var seen = Set<String>()
            for entry in group.entries where !entry.text.isEmpty && seen.insert(entry.text).inserted {
                text += "  - \(entry.text)\n"
            }
        }
        return Standup(day: day, text: text)
    }

    private func date(of day: Day) -> Date? {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    }

    private func previousDay(before day: Day) -> Day {
        date(of: day).flatMap { calendar.date(byAdding: .day, value: -1, to: $0) }.map { Day($0, in: calendar) } ?? day
    }

    private func weekdayName(of day: Day) -> String {
        guard let date = date(of: day) else { return "" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date)
    }

    /// The `count`th working day before `day`; nil if no weekday is a working day.
    func workingDay(_ count: Int, before day: Day) -> Day? {
        guard !settings.workHours.weekdays.isEmpty,
              var date = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
        else { return nil }
        var found = 0
        while found < count {
            guard let previous = calendar.date(byAdding: .day, value: -1, to: date) else { return nil }
            date = previous
            if settings.workHours.weekdays.contains(calendar.component(.weekday, from: date)) { found += 1 }
        }
        return Day(date, in: calendar)
    }
}
