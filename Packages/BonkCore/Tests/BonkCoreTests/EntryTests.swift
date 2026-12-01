import Foundation
import Testing
import BonkCore

@Suite("Adding an Entry")
struct EntryTests {
    @Test("appends the Entry to today's day file")
    func appendsToDayFile() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        try fixture.folder.addEntry("fixing auth redirect", project: "Admin")
        #expect(fixture.read("2026-12-01.md") == "- 10:58 [Admin] fixing auth redirect\n")
    }

    @Test("keeps a hand edit made to the day file between two Entries")
    func reReadsBeforeWriting() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        let folder = fixture.folder
        try folder.addEntry("fixing auth redirect", project: "Admin")
        fixture.write("2026-12-01.md", "- 10:58 [Admin] fixing the auth redirect loop\nsome scribble")
        fixture.set("2026-12-01 12:02")
        try folder.addEntry("support emails", project: "Admin")
        #expect(fixture.read("2026-12-01.md") == """
            - 10:58 [Admin] fixing the auth redirect loop
            some scribble
            - 12:02 [Admin] support emails

            """)
    }

    @Test("allows empty text")
    func emptyText() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        try fixture.folder.addEntry("", project: "Admin")
        #expect(fixture.read("2026-12-01.md") == "- 10:58 [Admin]\n")
    }

    @Test("creates the data folder if it does not exist yet")
    func createsFolder() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        let nested = fixture.url.appendingPathComponent("Bonk", isDirectory: true)
        let folder = DataFolder(url: nested, clock: { fixture.now }, calendar: fixture.calendar)
        try folder.addEntry("hi", project: "Admin")
        #expect(fixture.read("Bonk/2026-12-01.md") == "- 10:58 [Admin] hi\n")
    }
}
