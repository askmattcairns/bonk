import Foundation
import Testing
import BonkCore

/// A fake activity provider: the test says when the Mac went inactive and came back.
final class FakeActivity: ActivityProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var since: Date?
    private var ended: (@Sendable (DateInterval) -> Void)?

    var inactiveSince: Date? { lock.withLock { since } }

    func start(ended: @escaping @Sendable (DateInterval) -> Void) {
        lock.withLock { self.ended = ended }
    }

    /// The Mac locks or goes idle.
    func leave(at date: Date) {
        lock.withLock { since = date }
    }

    /// The Mac is unlocked or used again: reports the stretch.
    func comeBack(at date: Date) {
        let (start, ended) = lock.withLock {
            defer { since = nil }
            return (since!, self.ended)
        }
        ended?(DateInterval(start: start, end: date))
    }
}

extension Fixture {
    /// A folder whose Mac activity comes from `activity`, with each ended stretch recorded as Away.
    func folder(activity: FakeActivity) -> DataFolder {
        let folder = DataFolder(url: url, clock: { [self] in now }, calendar: calendar, activity: activity)
        activity.start { stretch in _ = try! folder.recordAway(stretch) }
        return folder
    }

    func date(_ text: String) -> Date {
        Fixture.date(text, calendar: calendar)
    }

    /// The fake Mac goes inactive at `from` and comes back at `to`; the clock moves to `to`.
    func away(_ activity: FakeActivity, from: String, to: String) {
        activity.leave(at: date(from))
        set(to)
        activity.comeBack(at: date(to))
    }
}

@Suite("Recording Away")
struct RecordAwayTests {
    let fixture = Fixture(now: "2026-12-01 10:00")
    let activity = FakeActivity()

    @Test("a stretch of 15 minutes or more is written as an Away line as soon as it ends")
    func written() throws {
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n")
        _ = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 12:02", to: "2026-12-01 12:58")
        #expect(fixture.read("2026-12-01.md") == "- 09:40 [Admin] email\n- 12:02–12:58 away\n")
    }

    @Test("a stretch under 15 minutes isn't Away", arguments: ["12:13", "12:00"])
    func tooShort(end: String) throws {
        _ = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 11:59", to: "2026-12-01 \(end)")
        #expect(fixture.read("2026-12-01.md") == nil)
    }

    @Test("follows the configured Away threshold")
    func configuredThreshold() throws {
        let folder = DataFolder(
            url: fixture.url, clock: { [fixture] in fixture.now }, calendar: fixture.calendar,
            settings: Settings(awayThreshold: 30 * 60))
        #expect(try folder.recordAway(DateInterval(start: fixture.date("2026-12-01 12:00"), end: fixture.date("2026-12-01 12:29"))) == nil)
        #expect(try folder.recordAway(DateInterval(start: fixture.date("2026-12-01 12:00"), end: fixture.date("2026-12-01 12:30")))
                == AwayPeriod(start: TimeOfDay(hour: 12, minute: 0), end: TimeOfDay(hour: 12, minute: 30)))
    }

    @Test("a stretch overnight is recorded from midnight in the day it ended")
    func overnight() throws {
        _ = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 18:10", to: "2026-12-02 08:45")
        #expect(fixture.read("2026-12-01.md") == nil)
        #expect(fixture.read("2026-12-02.md") == "- 00:00–08:45 away\n")
    }

    @Test("is part of today's Log, beside the Entries")
    func inLog() throws {
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n- 12:02-12:58 away\n")
        let folder = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 13:30", to: "2026-12-01 14:00")
        let log = try folder.today()
        #expect(log.away == [
            AwayPeriod(start: TimeOfDay(hour: 12, minute: 2), end: TimeOfDay(hour: 12, minute: 58)),
            AwayPeriod(start: TimeOfDay(hour: 13, minute: 30), end: TimeOfDay(hour: 14, minute: 0)),
        ])
        #expect(log.entries.count == 1)
        #expect(log.unparsedLines.isEmpty)
    }
}

@Suite("What an Entry covers, with Away")
struct AwayCoverageTests {
    let fixture = Fixture(now: "2026-12-01 10:00")
    let activity = FakeActivity()

    init() {
        fixture.write("projects.md", "- Bonk\n")
    }

    @Test("leaves out the Away period since the previous Entry")
    func leavesOutAway() throws {
        fixture.write("2026-12-01.md", "- 10:00 [Admin] email\n")
        let folder = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 11:00", to: "2026-12-01 11:45")
        fixture.set("2026-12-01 12:15")
        try folder.addEntry("hotkey", project: "Bonk")
        // Admin 09:00–10:00; Bonk covers the Gap 10:00–11:00 and 11:45–12:15, not the Away.
        #expect(try folder.timeByProject() == [
            ProjectTime(project: "Bonk", minutes: 90), ProjectTime(project: "Admin", minutes: 60),
        ])
    }

    @Test("takes in the Away since the previous Entry when the user logs it, keeping it marked as logged")
    func loggedAway() throws {
        fixture.write("2026-12-01.md", "- 08:00-08:30 away\n- 10:00 [Admin] email\n- 10:20–10:40 away\n")
        let folder = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 11:00", to: "2026-12-01 11:45")
        fixture.set("2026-12-01 12:15")
        try folder.addEntry("offsite with client", project: "Bonk", logAway: true)
        // Both Away periods since the 10:00 Entry become part of it; the earlier one stays Away.
        #expect(fixture.read("2026-12-01.md") == """
            - 08:00-08:30 away
            - 10:00 [Admin] email
            - 10:20–10:40 away (logged)
            - 11:00–11:45 away (logged)
            - 12:15 [Bonk] offsite with client

            """)
        #expect(try folder.timeByProject().first == ProjectTime(project: "Bonk", minutes: 135))
        let log = try folder.today()
        #expect(log.away == [AwayPeriod(start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 8, minute: 30))])
        #expect(log.loggedAway == [
            AwayPeriod(start: TimeOfDay(hour: 10, minute: 20), end: TimeOfDay(hour: 10, minute: 40), isLogged: true),
            AwayPeriod(start: TimeOfDay(hour: 11, minute: 0), end: TimeOfDay(hour: 11, minute: 45), isLogged: true),
        ])
        #expect(log.unparsedLines.isEmpty)
        #expect(try folder.review(of: Day(year: 2026, month: 12, day: 1)).awayMinutes == 30)
        #expect(try folder.sinceLastEntry().away.isEmpty)
    }

}

/// 2026-12-01 is a Tuesday.
@Suite("The Bonk clock and Away")
struct AwayBonkClockTests {
    let fixture = Fixture(now: "2026-12-01 10:00")
    let activity = FakeActivity()

    init() {
        fixture.write("2026-12-01.md", "- 10:00 [Admin] email\n")
    }

    @Test("doesn't count Away time")
    func skipsAway() throws {
        let folder = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 10:30", to: "2026-12-01 11:15")
        #expect(try folder.nextBonk() == fixture.date("2026-12-01 11:45"))
    }

    @Test("starts after an overnight Away that runs into work hours")
    func awayBeforeWorkHours() throws {
        fixture.write("2026-12-01.md", "- 00:00–09:30 away\n")
        #expect(try fixture.folder.nextBonk() == fixture.date("2026-12-01 10:30"))
    }

    @Test("isn't moved by Away after the Bonk came due")
    func awayAfterDue() throws {
        let folder = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 11:30", to: "2026-12-01 12:30")
        #expect(try folder.nextBonk() == fixture.date("2026-12-01 11:00"))
    }

    @Test("is held while the Mac has been away for the Away threshold")
    func heldWhileAway() throws {
        let folder = fixture.folder(activity: activity)
        activity.leave(at: fixture.date("2026-12-01 10:40"))
        fixture.set("2026-12-01 11:10")
        // 40 minutes counted before leaving; 20 to go once back.
        #expect(try folder.nextBonk() == fixture.date("2026-12-01 11:30"))
    }

    @Test("isn't held by inactivity shorter than the Away threshold")
    func notHeldWhenBriefly() throws {
        let folder = fixture.folder(activity: activity)
        activity.leave(at: fixture.date("2026-12-01 10:50"))
        fixture.set("2026-12-01 11:00")
        #expect(try folder.nextBonk() == fixture.date("2026-12-01 11:00"))
    }
}

@Suite("Away and Gap since the last Entry, for the Bonk panel")
struct SinceLastEntryTests {
    let fixture = Fixture(now: "2026-12-01 10:00")
    let activity = FakeActivity()

    @Test("shows the Away periods since the last Entry and the Gap the Entry covers")
    func awayAndGap() throws {
        fixture.write("2026-12-01.md", "- 09:15–09:40 away\n- 11:00 [Admin] email\n")
        let folder = fixture.folder(activity: activity)
        fixture.away(activity, from: "2026-12-01 12:02", to: "2026-12-01 12:58")
        fixture.set("2026-12-01 13:30")
        let since = try folder.sinceLastEntry()
        #expect(since.since == TimeOfDay(hour: 11, minute: 0))
        #expect(since.away == [AwayPeriod(start: TimeOfDay(hour: 12, minute: 2), end: TimeOfDay(hour: 12, minute: 58))])
        // 11:00–12:02 and 12:58–13:30.
        #expect(since.gapMinutes == 94)
    }

    @Test("runs from the work-hours start before the first Entry of the day")
    func firstEntry() throws {
        fixture.set("2026-12-01 10:30")
        let since = try fixture.folder.sinceLastEntry()
        #expect(since.since == TimeOfDay(hour: 9, minute: 0))
        #expect(since.away.isEmpty)
        #expect(since.gapMinutes == 90)
    }

    @Test("has no Gap right after an Entry")
    func noGap() throws {
        fixture.write("projects.md", "- Bonk\n")
        try fixture.folder.addEntry("hotkey", project: "Bonk")
        #expect(try fixture.folder.sinceLastEntry().gapMinutes == 0)
    }
}
