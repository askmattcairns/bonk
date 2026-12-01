import Foundation
import Testing
import BonkCore

@Suite("Today's Log")
struct LogTests {
    @Test("lists today's Entries in time order")
    func timeOrder() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("2026-12-01.md", """
            - 14:10 [Admin] support emails
            - 10:58 [ClientGiant] fixing auth redirect
            - 17:30 [Bonk] wired up hotkey (end)
            - 12:00 [Bonk]

            """)
        let log = try fixture.folder.today()
        #expect(log.entries == [
            Entry(time: TimeOfDay(hour: 10, minute: 58), project: "ClientGiant", text: "fixing auth redirect"),
            Entry(time: TimeOfDay(hour: 12, minute: 0), project: "Bonk", text: ""),
            Entry(time: TimeOfDay(hour: 14, minute: 10), project: "Admin", text: "support emails"),
            Entry(time: TimeOfDay(hour: 17, minute: 30), project: "Bonk", text: "wired up hotkey", closesDay: true),
        ])
        #expect(log.unparsedLines.isEmpty)
        #expect(log.fileName == "2026-12-01.md")
        #expect(log.entries.map(\.description) == [
            "10:58 [ClientGiant] fixing auth redirect",
            "12:00 [Bonk]",
            "14:10 [Admin] support emails",
            "17:30 [Bonk] wired up hotkey (end)",
        ])
    }

    @Test("is empty when there is no day file yet")
    func noDayFile() throws {
        let log = try Fixture().folder.today()
        #expect(log.entries.isEmpty)
        #expect(log.unparsedLines.isEmpty)
    }

    @Test("reports lines that don't parse, with their line numbers, and keeps Away lines quiet")
    func reportsUnparsedLines() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("2026-12-01.md", """
            - 10:58 [Admin] support
            - 12:02–12:58 away
            # notes from standup
            - 25:00 [Admin] impossible

            - 14:10 Admin missing brackets
            """)
        let log = try fixture.folder.today()
        #expect(log.entries.map(\.text) == ["support"])
        #expect(log.unparsedLines == [
            UnparsedLine(number: 3, text: "# notes from standup"),
            UnparsedLine(number: 4, text: "- 25:00 [Admin] impossible"),
            UnparsedLine(number: 6, text: "- 14:10 Admin missing brackets"),
        ])
    }

    @Test("never drops a line it can't parse when adding an Entry")
    func preservesUnparsedLines() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        let original = "# notes\n\n  - 25:00 [Admin] odd\t\n- 12:02–12:58 away\n"
        fixture.write("2026-12-01.md", original)
        try fixture.folder.addEntry("back", project: "Admin")
        #expect(fixture.read("2026-12-01.md") == original + "- 15:00 [Admin] back\n")
    }
}
