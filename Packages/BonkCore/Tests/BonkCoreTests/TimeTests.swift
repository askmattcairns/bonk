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

    @Test("starts at the first activity when that is after the work-hours start")
    func laterFirstActivity() throws {
        let times = try fixture.folder.timeByProject(firstActivity: TimeOfDay(hour: 10, minute: 15))
        #expect(times == [ProjectTime(project: "Admin", minutes: 60), ProjectTime(project: "Bonk", minutes: 45)])
    }

    @Test("starts at the work-hours start when the first activity is earlier")
    func earlierFirstActivity() throws {
        let times = try fixture.folder.timeByProject(firstActivity: TimeOfDay(hour: 7, minute: 40))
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
