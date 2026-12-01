import Foundation
import Testing
import BonkCore

/// 2026-12-01 is a Tuesday; 2026-11-30 a Monday. Work hours are Mon–Fri 09:00–17:30.
@Suite("The Resume")
struct ResumeTests {
    @Test("shows the last Entry, from an earlier day when today has none")
    func lastEntry() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        fixture.write("2026-11-27.md", "- 10:00 [Admin] email\n")
        fixture.write("2026-11-30.md", "- 10:00 [ClientGiant] auth redirect\n- 17:30 [Bonk] wired up hotkey (end)\n")
        let resume = try fixture.folder.resume()
        #expect(resume.lastEntry == ResumeEntry(
            day: Day(year: 2026, month: 11, day: 30),
            entry: Entry(time: TimeOfDay(hour: 17, minute: 30), project: "Bonk", text: "wired up hotkey", closesDay: true)))
    }

    @Test("shows the last Entry for each Project active in the last 5 working days, most recent first")
    func activeProjects() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        fixture.write("projects.md", "- ClientGiant\n- Bonk (aliases: Bonker)\n- Ledger\n")
        // Monday 23 November is 6 working days back: out of range.
        fixture.write("2026-11-23.md", "- 10:00 [Ledger] reconcile\n")
        fixture.write("2026-11-24.md", "- 10:00 [ClientGiant] auth redirect\n- 11:00 [Bonker] menu\n")
        fixture.write("2026-11-28.md", "- 10:00 [ClientGiant] weekend fix\n")
        fixture.write("2026-11-30.md", "- 10:00 [Admin] email\n- 11:00 [Bonk] hotkey\n- 12:00 [Admin] support\n")
        let resume = try fixture.folder.resume()
        #expect(resume.projects.map(\.project) == ["Admin", "Bonk", "ClientGiant"])
        #expect(resume.projects.map(\.lastEntry.entry.text) == ["support", "hotkey", "weekend fix"])
        #expect(resume.projects.map(\.lastEntry.day.day) == [30, 30, 28])
    }

    @Test("shows each active Project's Kept Thoughts, in Inbox order")
    func keptThoughts() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        fixture.write("projects.md", "- ClientGiant\n- Bonk (aliases: Bonker)\n- Ledger\n")
        fixture.write("2026-11-30.md", "- 10:00 [ClientGiant] auth redirect\n- 11:00 [Bonk] hotkey\n")
        fixture.write("inbox.md", """
            - [ ] rotate the API keys [ClientGiant] (2026-11-20)
            - [x] add tests [ClientGiant] (done 2026-11-30)
            - [-] try Rust [Bonker] (dropped 2026-11-30)
            - [ ] menu-bar icon [Bonker] (2026-11-25)
            - [ ] chase invoice [Ledger] (2026-11-30)
            - [ ] buy a new chair (2026-11-30)
            - [ ] tidy README [bonk] (2026-11-29)

            """)
        let resume = try fixture.folder.resume()
        #expect(resume.projects.map(\.project) == ["Bonk", "ClientGiant"])
        #expect(resume.projects.map { $0.thoughts.map(\.text) } == [
            ["menu-bar icon", "tidy README"],
            ["rotate the API keys"],
        ])
    }

    @Test("is due in the first Bonk of the day, before any Entry today")
    func dueFirstThing() throws {
        let fixture = Fixture(now: "2026-12-01 10:00")
        fixture.write("2026-11-30.md", "- 17:30 [Bonk] hotkey (end)\n")
        #expect(try fixture.folder.isResumeDue())
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n")
        #expect(try !fixture.folder.isResumeDue())
    }

    @Test("is due after 2 hours or more Away since the last Entry, not less")
    func dueAfterLongBreak() throws {
        let fixture = Fixture(now: "2026-12-01 14:30")
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n- 10:00–11:59 away\n")
        #expect(try !fixture.folder.isResumeDue())
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n- 10:00–11:59 away\n- 12:00–14:00 away\n")
        #expect(try fixture.folder.isResumeDue())
        // Away before the last Entry has already been picked up.
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n- 12:00–14:00 away\n- 14:10 [Bonk] hotkey\n")
        #expect(try !fixture.folder.isResumeDue())
    }

    @Test("is due while a long Away is still going on")
    func dueDuringOngoingAway() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n")
        let activity = FakeActivity()
        let folder = fixture.folder(activity: activity)
        activity.leave(at: fixture.date("2026-12-01 12:00"))
        fixture.set("2026-12-01 13:59")
        #expect(try !folder.isResumeDue())
        fixture.set("2026-12-01 14:00")
        #expect(try folder.isResumeDue())
    }

    @Test("follows the configured long-break threshold")
    func configuredThreshold() throws {
        let fixture = Fixture(now: "2026-12-01 14:30")
        fixture.write("2026-12-01.md", "- 09:40 [Admin] email\n- 12:00–12:45 away\n")
        let folder = DataFolder(
            url: fixture.url, clock: { [fixture] in fixture.now }, calendar: fixture.calendar,
            settings: Settings(longBreakThreshold: 45 * 60))
        #expect(try folder.isResumeDue())
    }

    @Test("the Standup is a markdown summary of the previous working day's Log, by Project, most time first")
    func standup() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        fixture.write("projects.md", "- ClientGiant\n- Bonk (aliases: Bonker)\n")
        fixture.write("2026-11-30.md", """
            - 09:30 [Admin] email
            - 11:00 [ClientGiant] auth redirect
            - 12:00–13:00 away
            - 14:00 [Bonker] hotkey
            - 15:00 [ClientGiant]
            - 16:00 [ClientGiant] auth redirect
            - 17:30 [Bonk] wired up menu (end)

            """)
        fixture.write("2026-12-01.md", "- 09:00 [Admin] today's email\n")
        let standup = try fixture.folder.standup()
        #expect(standup.day == Day(year: 2026, month: 11, day: 30))
        // ClientGiant 09:30–11:00 + 14:00–16:00; Bonk 11:00–14:00 less Away + 16:00–17:30, tied and
        // used later; Admin 09:00–09:30. A blank Entry and a repeated text add no line.
        #expect(standup.text == """
            **Monday 2026-11-30**

            - **ClientGiant** (3h 30m)
              - auth redirect
            - **Bonk** (3h 30m)
              - hotkey
              - wired up menu
            - **Admin** (30m)
              - email

            """)
    }

    @Test("Monday's Standup covers Friday", arguments: ["2026-11-30 09:05", "2026-11-28 12:00", "2026-11-29 12:00"])
    func mondayUsesFriday(now: String) throws {
        let fixture = Fixture(now: now)
        fixture.write("2026-11-26.md", "- 10:00 [Admin] Thursday\n")
        fixture.write("2026-11-27.md", "- 10:00 [Admin] Friday\n")
        let standup = try fixture.folder.standup()
        #expect(standup.day == Day(year: 2026, month: 11, day: 27))
        #expect(standup.text == "**Friday 2026-11-27**\n\n- **Admin** (1h)\n  - Friday\n")
    }

    @Test("the Standup of a day with no Entries says so")
    func emptyStandup() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        #expect(try fixture.folder.standup().text == "**Monday 2026-11-30**\n\nNo Entries.\n")
    }

    @Test("counts today among the active days")
    func today() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("2026-12-01.md", "- 10:00 [Bonk] hotkey\n")
        let resume = try fixture.folder.resume()
        #expect(resume.projects.map(\.project) == ["Bonk"])
        #expect(resume.lastEntry?.entry.text == "hotkey")
    }
}
