import Foundation
import Testing
import BonkCore

/// 2026-12-01 is a Tuesday. Work hours are 09:00–17:30.
@Suite("The Review")
struct ReviewTests {
    let tuesday = Day(year: 2026, month: 12, day: 1)

    @Test("groups the Log by Project, most time first, with each Project's Entries in time order")
    func groupsByProject() throws {
        let fixture = Fixture(now: "2026-12-01 18:00")
        fixture.write("2026-12-01.md", """
            - 09:30 [Admin] email
            - 10:00 [ClientGiant] auth redirect
            - 11:30 [Bonk] hotkey
            - 12:15 [ClientGiant] tests
            - 17:30 [Bonk] wired up menu (end)

            """)
        let review = try fixture.folder.review(of: tuesday)
        #expect(review.day == tuesday)
        #expect(review.isClosed)
        // Bonk 10:00–11:30 and 12:15–17:30; ClientGiant 09:30–10:00 and 11:30–12:15; Admin 09:00–09:30.
        #expect(review.projects.map(\.time) == [
            ProjectTime(project: "Bonk", minutes: 405),
            ProjectTime(project: "ClientGiant", minutes: 75),
            ProjectTime(project: "Admin", minutes: 30),
        ])
        #expect(review.projects[0].entries.map(\.description) == [
            "11:30 [Bonk] hotkey", "17:30 [Bonk] wired up menu (end)",
        ])
        #expect(review.projects[1].entries.map(\.text) == ["auth redirect", "tests"])
        #expect(review.awayMinutes == 0)
        #expect(review.gapMinutes == 0)
    }

    @Test("totals Away, counting overlapping Away periods once, and leaves it out of Project time")
    func awayTotal() throws {
        let fixture = Fixture(now: "2026-12-01 18:00")
        fixture.write("2026-12-01.md", """
            - 10:00 [Admin] email
            - 12:02–12:58 away
            - 12:30–13:10 away
            - 14:10 [ClientGiant] auth redirect
            - 17:30 [Bonk] menu (end)

            """)
        let review = try fixture.folder.review(of: tuesday)
        #expect(review.awayMinutes == 68)  // 12:02–13:10
        #expect(review.projects.first { $0.project == "ClientGiant" }?.time.minutes == 250 - 68)
        #expect(review.gapMinutes == 0)
    }

    @Test("totals the Gap: work-hours time after the last Entry that isn't Away, on a day left open")
    func gapOnOpenDay() throws {
        let fixture = Fixture(now: "2026-12-02 09:00")
        fixture.write("2026-12-01.md", """
            - 10:00 [Admin] email
            - 11:00–11:20 away
            - 12:00 [Bonk] hotkey
            - 15:00–15:30 away

            """)
        let review = try fixture.folder.review(of: tuesday)
        #expect(!review.isClosed)
        #expect(review.awayMinutes == 50)
        #expect(review.gapMinutes == 300)  // 12:00–17:30, less 30 minutes Away
    }

    @Test("counts today's Gap only up to now")
    func gapToday() throws {
        let fixture = Fixture(now: "2026-12-01 14:00")
        fixture.write("2026-12-01.md", "- 12:00 [Bonk] hotkey\n")
        #expect(try fixture.folder.review(of: tuesday).gapMinutes == 120)
    }

    @Test("has no Gap after the day was closed early")
    func closedEarly() throws {
        let fixture = Fixture(now: "2026-12-01 18:00")
        fixture.write("2026-12-01.md", "- 12:00 [Bonk] hotkey\n- 15:00 [Admin] email (end)\n")
        #expect(try fixture.folder.review(of: tuesday).gapMinutes == 0)
    }

    @Test("counts a working day with no Entries as all Gap, and a day off as none")
    func noEntries() throws {
        let fixture = Fixture(now: "2026-12-08 09:00")
        fixture.write("2026-12-05.md", "- 10:00 [Bonk] weekend hack\n")  // Saturday
        #expect(try fixture.folder.review(of: tuesday).gapMinutes == 510)
        #expect(try fixture.folder.review(of: Day(year: 2026, month: 12, day: 5)).gapMinutes == 0)
    }

    @Test("shows an unknown Project's Entries as written and offers it for adding")
    func unknownProject() throws {
        let fixture = Fixture(now: "2026-12-01 18:00")
        fixture.write("projects.md", "- Bonk (aliases: Worklog)\n")
        fixture.write("2026-12-01.md", "- 10:00 [worklog] menu\n- 11:00 [Mystery] something (end)\n")
        let review = try fixture.folder.review(of: tuesday)
        #expect(review.projects.map(\.project) == ["Bonk", "Mystery"])
        #expect(review.unknownProjects == ["Mystery"])
    }
}

@Suite("Reviewing past days")
struct PastReviewTests {
    @Test("lists the days that have a Log, most recent first, up to today")
    func loggedDays() throws {
        let fixture = Fixture(now: "2026-12-02 10:00")
        fixture.write("2026-11-30.md", "- 10:00 [Admin] email\n")
        fixture.write("2026-12-01.md", "- 10:00 [Admin] email\n")
        fixture.write("2026-12-03.md", "- 10:00 [Admin] from the future\n")
        fixture.write("inbox.md", "")
        fixture.write("notes.md", "")
        #expect(try fixture.folder.loggedDays() == [
            Day(year: 2026, month: 12, day: 1), Day(year: 2026, month: 11, day: 30),
        ])
    }

    @Test("reads a date written YYYY-MM-DD", arguments: [
        ("2026-12-01", Day(year: 2026, month: 12, day: 1)), ("2026-13-01", nil), ("yesterday", nil),
    ])
    func parseDay(text: String, day: Day?) {
        #expect(Day(text) == day)
    }

    @Test("Edit day gives that day's file, creating it empty if missing")
    func editPastDay() throws {
        let fixture = Fixture(now: "2026-12-02 10:00")
        fixture.write("2026-11-30.md", "- 10:00 [Admin] email\n")
        let existing = try fixture.folder.dayFile(Day(year: 2026, month: 11, day: 30))
        #expect(existing.lastPathComponent == "2026-11-30.md")
        #expect(fixture.read("2026-11-30.md") == "- 10:00 [Admin] email\n")
        _ = try fixture.folder.dayFile(Day(year: 2026, month: 12, day: 1))
        #expect(fixture.read("2026-12-01.md") == "")
    }
}
