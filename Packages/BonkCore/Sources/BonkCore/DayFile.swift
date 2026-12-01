import Foundation

/// A local calendar date: one day file, `YYYY-MM-DD.md`.
public struct Day: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, in calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }

    /// Reads a date written `YYYY-MM-DD`; nil if it isn't one or isn't a real date.
    public init?(_ text: String) {
        guard let match = text.wholeMatch(of: /(\d{4})-(\d\d)-(\d\d)/),
              let year = Int(match.1), let month = Int(match.2), let day = Int(match.3),
              DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day)
                .isValidDate else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Reads a day file name such as `2026-12-01.md`; nil for any other file.
    init?(fileName: String) {
        guard fileName.hasSuffix(".md") else { return nil }
        self.init(String(fileName.dropLast(3)))
    }

    var fileName: String {
        "\(self).md"
    }

    /// `YYYY-MM-DD`.
    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public static func < (lhs: Day, rhs: Day) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

/// A 24-hour local wall-clock time, written `HH:MM`.
public struct TimeOfDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    /// Parses two-digit `HH` and `MM` fields; nil if they aren't a valid 24-hour time.
    init?(hour: Substring, minute: Substring) {
        guard let hour = Int(hour), let minute = Int(minute),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.init(hour: hour, minute: minute)
    }

    init(_ date: Date, in calendar: Calendar) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        self.init(hour: parts.hour!, minute: parts.minute!)
    }

    public var description: String {
        String(format: "%02d:%02d", hour, minute)
    }

    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        (lhs.hour, lhs.minute) < (rhs.hour, rhs.minute)
    }
}

/// A timestamped record of what you were working on, belonging to one Project.
/// Written `- HH:MM [Project] text`, with an `(end)` suffix if it closed the day.
public struct Entry: Hashable, Sendable, CustomStringConvertible {
    public let time: TimeOfDay
    public let project: String
    public let text: String
    public let closesDay: Bool

    public init(time: TimeOfDay, project: String, text: String, closesDay: Bool = false) {
        self.time = time
        self.project = project
        self.text = text
        self.closesDay = closesDay
    }

    /// `HH:MM [Project] text`, plus ` (end)` if it closed the day.
    public var description: String {
        var line = "\(time) [\(project)]"
        if !text.isEmpty { line += " \(text)" }
        if closesDay { line += " (end)" }
        return line
    }

    /// The Entry's line in a day file.
    var line: String { "- \(description)" }
}

/// A line in a data file that doesn't match the format. It is kept untouched
/// in the file and reported, never dropped.
public struct UnparsedLine: Hashable, Sendable {
    /// 1-based line number in the file.
    public let number: Int
    public let text: String

    public init(number: Int, text: String) {
        self.number = number
        self.text = text
    }
}

/// One day's Log as read from its day file.
public struct DayLog: Sendable {
    public let day: Day
    /// The day's Entries in time order.
    public let entries: [Entry]
    /// The day's Away periods in time order, leaving out logged ones.
    public let away: [AwayPeriod]
    /// Away the user logged as part of an Entry, in time order. It counts as that
    /// Entry's time, so it is in neither the Away total nor the Gap.
    public let loggedAway: [AwayPeriod]
    public let unparsedLines: [UnparsedLine]

    /// Whether an Entry closed the day (its `(end)` suffix). Entries may follow it.
    public var isClosed: Bool { entries.contains(where: \.closesDay) }

    /// The day file's name in the data folder, e.g. `2026-12-01.md`.
    public var fileName: String { day.fileName }

    /// When the Mac was first active that day, if known: the end of the Away
    /// recorded from midnight (an inactive stretch overnight ends in this day file).
    public var firstActivity: TimeOfDay? {
        away.filter { $0.start == TimeOfDay(hour: 0, minute: 0) }.map(\.end).max()
    }
}

/// Reading the day file format: Entry lines, Away lines, blank lines, and anything else.
enum DayFile {
    nonisolated(unsafe) private static let entryLine =
        /^- (\d\d):(\d\d) \[([^\]]+)\](?: (.*?))?( \(end\))?$/
    nonisolated(unsafe) private static let awayLine =
        /^- (\d\d):(\d\d)[–-](\d\d):(\d\d) away( \(logged\))?$/

    static func parse(_ lines: [String], day: Day) -> DayLog {
        var entries: [Entry] = []
        var away: [AwayPeriod] = []
        var unparsed: [UnparsedLine] = []
        for (index, line) in lines.enumerated() {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if let entry = entry(from: line) {
                entries.append(entry)
            } else if let period = awayPeriod(from: line) {
                away.append(period)
            } else {
                unparsed.append(UnparsedLine(number: index + 1, text: line))
            }
        }
        // Stable sort: Entries at the same minute keep their file order.
        let sorted = entries.enumerated()
            .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
            .map(\.element)
        let byTime = { (a: AwayPeriod, b: AwayPeriod) in (a.start, a.end) < (b.start, b.end) }
        return DayLog(
            day: day, entries: sorted,
            away: away.filter { !$0.isLogged }.sorted(by: byTime),
            loggedAway: away.filter(\.isLogged).sorted(by: byTime),
            unparsedLines: unparsed)
    }

    private static func entry(from line: String) -> Entry? {
        guard let match = line.wholeMatch(of: entryLine),
              let time = TimeOfDay(hour: match.1, minute: match.2) else { return nil }
        return Entry(
            time: time,
            project: String(match.3),
            text: String(match.4 ?? ""),
            closesDay: match.5 != nil)
    }

    static func awayPeriod(from line: String) -> AwayPeriod? {
        guard let match = line.wholeMatch(of: awayLine),
              let start = TimeOfDay(hour: match.1, minute: match.2),
              let end = TimeOfDay(hour: match.3, minute: match.4) else { return nil }
        return AwayPeriod(start: start, end: end, isLogged: match.5 != nil)
    }
}
