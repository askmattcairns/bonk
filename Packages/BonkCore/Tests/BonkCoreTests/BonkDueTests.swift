import Foundation
import Testing
import BonkCore

/// 2026-12-01 is a Tuesday; 2026-12-04 a Friday; 2026-12-07 a Monday.
@Suite("When the next Bonk is due")
struct BonkDueTests {
    func date(_ text: String, _ fixture: Fixture) -> Date {
        Fixture.date(text, calendar: fixture.calendar)
    }

    @Test("an interval after the last Entry")
    func afterLastEntry() throws {
        let fixture = Fixture(now: "2026-12-01 10:30")
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n- 10:15 [Bonk] hotkey\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-01 11:15", fixture))
    }

    @Test("an interval after the work-hours start when there's no Entry today")
    func noEntryToday() throws {
        let fixture = Fixture(now: "2026-12-01 08:10")
        fixture.write("2026-11-30.md", "- 16:45 [Bonk] yesterday\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-01 10:00", fixture))
    }

    @Test("an interval after the work-hours start when the last Entry was before it")
    func entryBeforeWorkHours() throws {
        let fixture = Fixture(now: "2026-12-01 08:10")
        fixture.write("2026-12-01.md", "- 07:30 [Admin] early email\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-01 10:00", fixture))
    }

    @Test("can fall exactly at the work-hours end")
    func atWorkHoursEnd() throws {
        let fixture = Fixture(now: "2026-12-01 16:40")
        fixture.write("2026-12-01.md", "- 16:30 [Bonk] menu\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-01 17:30", fixture))
    }

    @Test("moves to the next working day when it would fall after work hours", arguments: [
        ("2026-12-01 16:40", "- 16:31 [Bonk] menu\n", "2026-12-02 10:00"),  // Tuesday → Wednesday
        ("2026-12-04 16:40", "- 16:31 [Bonk] menu\n", "2026-12-07 10:00"),  // Friday → Monday
    ])
    func afterWorkHours(now: String, log: String, due: String) throws {
        let fixture = Fixture(now: now)
        fixture.write(String(now.prefix(10)) + ".md", log)
        #expect(try fixture.folder.nextBonk() == date(due, fixture))
    }

    @Test("isn't today once work hours are over, even if a Bonk went unanswered")
    func unansweredAfterHours() throws {
        let fixture = Fixture(now: "2026-12-01 17:31")
        fixture.write("2026-12-01.md", "- 10:00 [Bonk] hotkey\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-02 10:00", fixture))
    }

    @Test("is still due while it goes unanswered during work hours")
    func unansweredInHours() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("2026-12-01.md", "- 10:00 [Bonk] hotkey\n")
        let due = try #require(try fixture.folder.nextBonk())
        #expect(due == date("2026-12-01 11:00", fixture))
        #expect(due <= fixture.now)
    }

    @Test("is never at a weekend", arguments: ["2026-12-05 11:00", "2026-12-06 08:00", "2026-12-06 23:00"])
    func weekend(now: String) throws {
        let fixture = Fixture(now: now)
        fixture.write(String(now.prefix(10)) + ".md", "- 10:00 [Bonk] weekend hack\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-07 10:00", fixture))
    }

    @Test("is reset by a new Entry")
    func entryResets() throws {
        let fixture = Fixture(now: "2026-12-01 11:20")
        fixture.write("2026-12-01.md", "- 10:00 [Bonk] hotkey\n")
        try fixture.folder.addEntry("menu icon", project: "Admin")
        #expect(try fixture.folder.nextBonk() == date("2026-12-01 12:20", fixture))
    }

    @Test("follows the configured interval and work hours")
    func configured() throws {
        let fixture = Fixture(now: "2026-12-05 10:00")  // Saturday
        var settings = Settings(bonkInterval: 30 * 60)
        settings.workHours = WorkHours(
            weekdays: [7], start: TimeOfDay(hour: 8, minute: 0), end: TimeOfDay(hour: 12, minute: 0))
        fixture.write("2026-12-05.md", "- 09:45 [Bonk] hotkey\n")
        let folder = DataFolder(
            url: fixture.url, clock: { [fixture] in fixture.now }, calendar: fixture.calendar, settings: settings)
        #expect(try folder.nextBonk() == date("2026-12-05 10:15", fixture))
        fixture.set("2026-12-05 12:01")
        #expect(try folder.nextBonk() == date("2026-12-12 08:30", fixture))
    }
}

@Suite("Snoozing a Bonk")
struct SnoozeTests {
    let fixture = Fixture(now: "2026-12-01 11:05")

    init() {
        fixture.write("2026-12-01.md", "- 10:00 [Bonk] hotkey\n")
    }

    func date(_ text: String) -> Date {
        Fixture.date(text, calendar: fixture.calendar)
    }

    @Test("postpones a due Bonk until the snooze ends", arguments: [
        (15, "2026-12-01 11:20"), (30, "2026-12-01 11:35"), (60, "2026-12-01 12:05"),
    ])
    func postpones(minutes: Int, due: String) throws {
        let until = fixture.now.addingTimeInterval(TimeInterval(minutes * 60))
        #expect(try fixture.folder.nextBonk(snoozedUntil: until) == date(due))
    }

    @Test("doesn't bring a Bonk forward")
    func doesNotBringForward() throws {
        try fixture.folder.addEntry("menu icon", project: "Admin")  // 11:05 → due 12:05
        #expect(try fixture.folder.nextBonk(snoozedUntil: date("2026-12-01 11:20")) == date("2026-12-01 12:05"))
    }

    @Test("that runs past work hours moves the Bonk to the next working day")
    func pastWorkHours() throws {
        fixture.set("2026-12-01 17:00")
        #expect(try fixture.folder.nextBonk(snoozedUntil: date("2026-12-01 18:00")) == date("2026-12-02 10:00"))
    }

    @Test("that has ended no longer postpones")
    func ended() throws {
        fixture.set("2026-12-01 12:00")
        #expect(try fixture.folder.nextBonk(snoozedUntil: date("2026-12-01 11:20")) == date("2026-12-01 11:00"))
    }
}
