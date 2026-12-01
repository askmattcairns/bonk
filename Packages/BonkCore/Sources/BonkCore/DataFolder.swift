import Foundation

/// The BonkCore facade: the data folder holding the Log (one day file per date),
/// `inbox.md` and `projects.md`. The app and the CLI go through this type only.
public struct DataFolder: Sendable {
    /// Bonk's version, shown by `bonk --version` and the menu-bar app.
    public static let version = "0.1.0"

    public let url: URL
    public let calendar: Calendar
    public let settings: Settings
    /// When the Mac was in use; nil if unknown (the CLI).
    public let activity: (any ActivityProvider)?
    /// Where Hints come from; nil if git activity isn't read (no Hints).
    public let git: (any GitHistory)?
    let clock: @Sendable () -> Date

    /// - Parameters:
    ///   - url: the data folder.
    ///   - clock: the current time; tests inject a fake one.
    ///   - calendar: decides the local day and `HH:MM` of each record.
    ///   - settings: work hours, Bonk interval, thresholds and scan root.
    ///   - activity: when the Mac was locked or idle, so an Away period still going
    ///     on holds back the Bonk clock. Ended stretches reach the day file through
    ///     `recordAway(_:)`.
    ///   - git: reads commits in linked repos, for Hints.
    public init(
        url: URL,
        clock: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = .current,
        settings: Settings = Settings(),
        activity: (any ActivityProvider)? = nil,
        git: (any GitHistory)? = nil
    ) {
        self.url = url
        self.activity = activity
        self.git = git
        self.clock = clock
        self.calendar = calendar
        self.settings = settings
    }

    /// Where the data folder is: `BONK_DIR` if set, else `configured` (the data
    /// folder chosen in Settings) if set, otherwise `iCloud Drive/Bonk/`.
    /// A leading `~` is expanded.
    public static func location(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        configured: String? = nil
    ) -> URL {
        for path in [environment["BONK_DIR"], configured] {
            guard let path, !path.isEmpty else { continue }
            if path == "~" { return home }
            if path.hasPrefix("~/") {
                return home.appendingPathComponent(String(path.dropFirst(2)), isDirectory: true)
            }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Bonk", isDirectory: true)
    }

    /// The data folder as the user configured it: Settings read fresh from
    /// `preferences`, at `location(environment:configured:)`. The app and the CLI
    /// both start here, so they agree on the folder.
    public static func configured(
        preferences: UserDefaults = Settings.sharedPreferences,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> DataFolder {
        let settings = Settings(preferences: preferences)
        return DataFolder(
            url: location(environment: environment, home: home, configured: settings.dataFolder),
            settings: settings)
    }

    /// Adds an Entry at the current time to today's day file.
    ///
    /// - Parameter project: a Project name or Alias from `projects.md`, or Admin,
    ///   matched case-insensitively. The Entry records the Project's listed name.
    ///   - logAway: the user chose to log the Away since the previous Entry as part
    ///     of this one: those Away lines are kept, marked `(logged)`, so the Entry
    ///     covers that time. The marks and the Entry land in one write.
    ///   - closesDay: the Entry closes the day (the Last Bonk, or "Close day"):
    ///     it is written with the `(end)` suffix.
    /// - Throws: `BonkError.unknownProject` if no Project answers to `project`;
    ///   `BonkError.archivedProject` if it is archived.
    @discardableResult
    public func addEntry(
        _ text: String, project: String? = nil, logAway: Bool = false, closesDay: Bool = false
    ) throws -> Entry {
        let resolved = try projectForNewRecord(named: project ?? lastUsedProject())
        let now = clock()
        let entry = Entry(
            time: TimeOfDay(now, in: calendar), project: resolved.name, text: text, closesDay: closesDay)
        let day = Day(now, in: calendar)
        try file(day.fileName).update { lines in
            if logAway, let since = coverageStart(of: DayFile.parse(lines, day: day)) {
                for index in lines.indices {
                    guard let away = DayFile.awayPeriod(from: lines[index]), !away.isLogged, away.end > since
                    else { continue }
                    lines[index] += AwayPeriod.loggedMark
                }
            }
            lines.append(entry.line)
        }
        return entry
    }

    /// Today's Log, read fresh from its day file.
    public func today() throws -> DayLog {
        try log(for: Day(clock(), in: calendar))
    }

    /// Today's day file, for "Edit day". Created empty if it doesn't exist yet,
    /// so an editor can open it; an existing file is left untouched.
    public func todayFile() throws -> URL {
        try dayFile(Day(clock(), in: calendar))
    }

    /// A day's file, for "Edit day" in the Review. Created empty if it doesn't
    /// exist yet, so an editor can open it; an existing file is left untouched.
    public func dayFile(_ day: Day) throws -> URL {
        let file = file(day.fileName)
        try file.create()
        return file.url
    }

    /// The days up to today that have a day file, most recent first.
    public func loggedDays() throws -> [Day] {
        let today = Day(clock(), in: calendar)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        return names.compactMap(Day.init(fileName:)).filter { $0 <= today }.sorted(by: >)
    }

    /// The Project list, read fresh from `projects.md`. Admin is always included.
    public func projects() throws -> ProjectList {
        ProjectsFile.parse(try file(ProjectsFile.name).lines())
    }

    /// The Project a new Entry or Thought goes to: the one that answers to `name`.
    /// - Throws: `BonkError.unknownProject` if none does; `BonkError.archivedProject` if it is archived.
    func projectForNewRecord(named name: String) throws -> Project {
        guard let project = try projects().project(named: name) else { throw BonkError.unknownProject(name) }
        guard !project.isArchived else { throw BonkError.archivedProject(project.name) }
        return project
    }

    /// The listed name of the Project of the most recent Entry, today or on an earlier
    /// day, skipping Entries whose Project is archived or unknown; Admin if there are none.
    public func lastUsedProject() throws -> String {
        let list = try projects()
        for day in try loggedDays() {
            for entry in try log(for: day).entries.reversed() {
                if let project = list.project(named: entry.project), !project.isArchived {
                    return project.name
                }
            }
        }
        return Project.adminName
    }

    func log(for day: Day) throws -> DayLog {
        DayFile.parse(try file(day.fileName).lines(), day: day)
    }

    /// Midnight at the start of `day`.
    func date(of day: Day) -> Date? {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    }

    /// Whether `day` falls on one of the work-hours weekdays.
    func isWorkingDay(_ day: Day) -> Bool {
        guard let date = date(of: day) else { return false }
        return settings.workHours.weekdays.contains(calendar.component(.weekday, from: date))
    }

    func file(_ name: String) -> LineFile {
        LineFile(url: url.appendingPathComponent(name))
    }
}
