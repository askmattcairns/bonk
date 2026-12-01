import Foundation
import Testing
import BonkCore

@Suite("Time per Project")
struct TimeTests {
    @Test("an Entry covers the time from the previous Entry to its own time")
    func coverageFromPreviousEntry() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("2026-12-01.md", """
            - 09:30 [Admin] email
            - 10:00 [ClientGiant] auth redirect
            - 11:30 [Bonk] hotkey
            - 12:15 [ClientGiant] tests

            """)
        let times = try fixture.folder.timeByProject()
        // Admin 09:00–09:30; ClientGiant 09:30–10:00 and 11:30–12:15; Bonk 10:00–11:30.
        #expect(times.map(\.project) == ["Bonk", "ClientGiant", "Admin"])
        #expect(times.map(\.minutes) == [90, 75, 30])
    }

    @Test("Entries outside work hours count toward their Project")
    func outOfHours() throws {
        let fixture = Fixture(now: "2026-12-01 22:00")
        fixture.write("2026-12-01.md", """
            - 08:00 [Admin] early email
            - 10:00 [ClientGiant] auth redirect
            - 17:30 [Admin] wrap up (end)
            - 21:00 [Bonk] evening hack

            """)
        let times = try fixture.folder.timeByProject()
        // ClientGiant 08:00–10:00; Admin 10:00–17:30; Bonk 17:30–21:00.
        #expect(times == [
            ProjectTime(project: "Admin", minutes: 450),
            ProjectTime(project: "Bonk", minutes: 210),
            ProjectTime(project: "ClientGiant", minutes: 120),
        ])
    }

    @Test("is rounded to the nearest 15 minutes for display", arguments: [
        ("09:07", 0, "0m"), ("09:08", 15, "15m"), ("09:52", 45, "45m"),
        ("09:53", 60, "1h"), ("11:23", 150, "2h 30m"),
    ])
    func rounding(time: String, rounded: Int, display: String) throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("2026-12-01.md", "- \(time) [Bonk] work\n")
        let bonk = try #require(try fixture.folder.timeByProject().first)
        #expect(bonk.roundedMinutes == rounded)
        #expect(bonk.rounded == display)
    }

    @Test("is empty when there are no Entries today")
    func noEntries() throws {
        #expect(try Fixture().folder.timeByProject().isEmpty)
    }
}

@Suite("Time per Project: the first Entry of the day")
struct FirstEntryTests {
    let fixture = Fixture(now: "2026-12-01 15:00")

    init() {
        fixture.write("2026-12-01.md", "- 11:00 [Bonk] hotkey\n- 12:00 [Admin] email\n")
    }

    @Test("starts at the first activity, the end of an overnight Away, when that is after the work-hours start")
    func laterFirstActivity() throws {
        fixture.write("2026-12-01.md", "- 00:00–10:15 away\n- 11:00 [Bonk] hotkey\n- 12:00 [Admin] email\n")
        let times = try fixture.folder.timeByProject()
        #expect(times == [ProjectTime(project: "Admin", minutes: 60), ProjectTime(project: "Bonk", minutes: 45)])
        #expect(try fixture.folder.review(of: Day(year: 2026, month: 12, day: 1)).projects.map(\.time) == times)
    }

    @Test("the Bonk panel looks back to the first activity before the first Entry")
    func sinceFirstActivity() throws {
        fixture.write("2026-12-01.md", "- 00:00–10:15 away\n")
        fixture.set("2026-12-01 10:45")
        let since = try fixture.folder.sinceLastEntry()
        #expect(since.since == TimeOfDay(hour: 10, minute: 15))
        #expect(since.away.isEmpty)
        #expect(since.gapMinutes == 30)
    }

    @Test("starts at the work-hours start when the first activity is earlier")
    func earlierFirstActivity() throws {
        fixture.write("2026-12-01.md", "- 00:00–07:40 away\n- 11:00 [Bonk] hotkey\n- 12:00 [Admin] email\n")
        let times = try fixture.folder.timeByProject()
        #expect(times.first { $0.project == "Bonk" }?.minutes == 120)
    }

    @Test("starts at the configured work-hours start")
    func configuredWorkHours() throws {
        var settings = Settings()
        settings.workHours.start = TimeOfDay(hour: 8, minute: 30)
        let folder = DataFolder(
            url: fixture.url, clock: { [fixture] in fixture.now }, calendar: fixture.calendar, settings: settings)
        #expect(try folder.timeByProject().first { $0.project == "Bonk" }?.minutes == 150)
    }
}

/// 2026-12-05 is a Saturday, outside the default work days.
@Suite("Time per Project: a day off")
struct DayOffTests {
    let fixture = Fixture(now: "2026-12-05 16:00")

    @Test("the first Entry starts at the first activity, even before the work-hours start")
    func firstActivity() throws {
        fixture.write("2026-12-05.md", "- 00:00–07:30 away\n- 08:30 [Bonk] weekend hack\n- 09:15 [Admin] email\n")
        #expect(try fixture.folder.timeByProject() == [
            ProjectTime(project: "Bonk", minutes: 60), ProjectTime(project: "Admin", minutes: 45),
        ])
    }

    @Test("with no known first activity, the first Entry covers nothing")
    func unknownFirstActivity() throws {
        fixture.write("2026-12-05.md", "- 14:00 [Bonk] weekend hack\n- 15:00 [Admin] email\n")
        #expect(try fixture.folder.timeByProject() == [
            ProjectTime(project: "Admin", minutes: 60), ProjectTime(project: "Bonk", minutes: 0),
        ])
        let since = try fixture.folder.sinceLastEntry()
        #expect(since.since == TimeOfDay(hour: 15, minute: 0))
    }

    @Test("with no known first activity and no Entry yet, the Bonk panel has no Gap")
    func noGapBeforeFirstEntry() throws {
        let since = try fixture.folder.sinceLastEntry()
        #expect(since.since == TimeOfDay(hour: 16, minute: 0))
        #expect(since.gapMinutes == 0)
    }
}
