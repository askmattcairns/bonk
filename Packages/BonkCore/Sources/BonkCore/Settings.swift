import Foundation

/// The user's settings. They live in app preferences (shared with the CLI),
/// not in the data folder. Defaults are the v1 spec's.
public struct Settings: Hashable, Sendable {
    public var workHours: WorkHours
    /// Time after the last Entry before a Bonk fires.
    public var bonkInterval: TimeInterval
    /// Idle or locked time after which the Mac counts as Away.
    public var awayThreshold: TimeInterval
    /// Away time after which the next Bonk shows the Resume.
    public var longBreakThreshold: TimeInterval
    /// Where Project suggestions look for git repositories.
    public var scanRoot: String

    public init(
        workHours: WorkHours = WorkHours(),
        bonkInterval: TimeInterval = 60 * 60,
        awayThreshold: TimeInterval = 15 * 60,
        longBreakThreshold: TimeInterval = 2 * 60 * 60,
        scanRoot: String = "~/code"
    ) {
        self.workHours = workHours
        self.bonkInterval = bonkInterval
        self.awayThreshold = awayThreshold
        self.longBreakThreshold = longBreakThreshold
        self.scanRoot = scanRoot
    }
}

/// The days and hours Bonks fire.
public struct WorkHours: Hashable, Sendable {
    /// `Calendar` weekday numbers (1 = Sunday … 7 = Saturday).
    public var weekdays: Set<Int>
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(
        weekdays: Set<Int> = [2, 3, 4, 5, 6],
        start: TimeOfDay = TimeOfDay(hour: 9, minute: 0),
        end: TimeOfDay = TimeOfDay(hour: 17, minute: 30)
    ) {
        self.weekdays = weekdays
        self.start = start
        self.end = end
    }
}
