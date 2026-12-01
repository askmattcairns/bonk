import Foundation
import Testing
import BonkCore

/// 2026-12-01 is a Tuesday.
@Suite("Closing the day")
struct CloseDayTests {
    @Test("an Entry that closes the day gets the (end) suffix")
    func endSuffix() throws {
        let fixture = Fixture(now: "2026-12-01 17:30")
        fixture.write("2026-12-01.md", "- 16:30 [Admin] email\n")
        let entry = try fixture.folder.addEntry("wired up hotkey", project: "Admin", closesDay: true)
        #expect(entry.closesDay)
        #expect(fixture.read("2026-12-01.md") == "- 16:30 [Admin] email\n- 17:30 [Admin] wired up hotkey (end)\n")
        #expect(try fixture.folder.today().isClosed)
    }

    @Test("a day is open until an Entry closes it")
    func openUntilClosed() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("2026-12-01.md", "- 10:00 [Admin] email\n")
        #expect(try !fixture.folder.today().isClosed)
    }
}

/// 2026-12-01 is a Tuesday; 2026-12-04 a Friday; 2026-12-07 a Monday. Work hours end 17:30.
@Suite("The Last Bonk")
struct LastBonkTests {
    func date(_ text: String, _ fixture: Fixture) -> Date {
        Fixture.date(text, calendar: fixture.calendar)
    }

    @Test("fires at the end of work hours when the next Bonk would fall after them")
    func atWorkHoursEnd() throws {
        let fixture = Fixture(now: "2026-12-01 16:40")
        fixture.write("2026-12-01.md", "- 16:31 [Bonk] menu\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-01 17:30", fixture))
        #expect(try !fixture.folder.isLastBonkDue())
        fixture.set("2026-12-01 17:30")
        #expect(try fixture.folder.isLastBonkDue())
    }

    @Test("stays due after work hours until the day is closed", arguments: ["2026-12-01 17:31", "2026-12-01 21:00"])
    func staysDue(now: String) throws {
        let fixture = Fixture(now: now)
        fixture.write("2026-12-01.md", "- 10:00 [Bonk] hotkey\n")
        let due = try #require(try fixture.folder.nextBonk())
        #expect(due == date("2026-12-01 17:30", fixture))
        #expect(try fixture.folder.isLastBonkDue())
    }

    @Test("an unanswered Bonk becomes the Last Bonk once work hours end")
    func unansweredBecomesLast() throws {
        let fixture = Fixture(now: "2026-12-01 17:00")
        fixture.write("2026-12-01.md", "- 15:00 [Bonk] hotkey\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-01 16:00", fixture))
        #expect(try !fixture.folder.isLastBonkDue())
        fixture.set("2026-12-01 17:45")
        #expect(try fixture.folder.isLastBonkDue())
    }

    @Test("isn't carried over to the next day")
    func notCarriedOver() throws {
        let fixture = Fixture(now: "2026-12-02 08:00")
        fixture.write("2026-12-01.md", "- 10:00 [Bonk] hotkey\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-02 10:00", fixture))
        #expect(try !fixture.folder.isLastBonkDue())
    }

    @Test("answering it closes the day: no more Bonks until the next working day", arguments: [
        ("2026-12-01 17:35", "2026-12-02 10:00"),  // Tuesday → Wednesday
        ("2026-12-04 17:35", "2026-12-07 10:00"),  // Friday → Monday
    ])
    func answered(now: String, next: String) throws {
        let fixture = Fixture(now: now)
        try fixture.folder.addEntry("wrap up", project: "Admin", closesDay: true)
        #expect(try fixture.folder.nextBonk() == date(next, fixture))
        #expect(try !fixture.folder.isLastBonkDue())
    }

    @Test("closing the day early stops the day's Bonks, even with later Entries")
    func closedEarly() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        try fixture.folder.addEntry("done for today", project: "Admin", closesDay: true)
        #expect(try fixture.folder.nextBonk() == date("2026-12-02 10:00", fixture))
        fixture.set("2026-12-01 16:00")
        try fixture.folder.addEntry("one more thing", project: "Admin")
        fixture.set("2026-12-01 17:40")
        #expect(try fixture.folder.nextBonk() == date("2026-12-02 10:00", fixture))
        #expect(try !fixture.folder.isLastBonkDue())
    }

    @Test("can be snoozed past the end of work hours")
    func snoozed() throws {
        let fixture = Fixture(now: "2026-12-01 17:30")
        fixture.write("2026-12-01.md", "- 16:45 [Bonk] menu\n")
        let until = date("2026-12-01 17:45", fixture)
        #expect(try fixture.folder.nextBonk(snoozedUntil: until) == until)
    }

    @Test("snoozed past midnight waits for the next working day")
    func snoozedPastMidnight() throws {
        let fixture = Fixture(now: "2026-12-01 23:30")
        fixture.write("2026-12-01.md", "- 16:45 [Bonk] menu\n")
        #expect(try fixture.folder.nextBonk(snoozedUntil: date("2026-12-02 00:30", fixture))
                == date("2026-12-02 10:00", fixture))
    }

    @Test("doesn't fire on a day off")
    func dayOff() throws {
        let fixture = Fixture(now: "2026-12-05 18:00")  // Saturday
        fixture.write("2026-12-05.md", "- 10:00 [Bonk] weekend hack\n")
        #expect(try fixture.folder.nextBonk() == date("2026-12-07 10:00", fixture))
        #expect(try !fixture.folder.isLastBonkDue())
    }
}
