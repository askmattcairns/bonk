import Foundation
import Testing
import BonkCore

@Suite("Projects")
struct ProjectTests {
    static let projectsFile = """
        - Admin
        - ClientGiant (repos: ~/code/clientgiant-api, ~/code/clientgiant-web)
        - Bonk (repos: ~/code/@matt-cairns/bonk) (aliases: Worklog, Timekeeper)
        - Old Thing (archived)

        """

    @Test("Admin exists even with no projects.md")
    func adminAlwaysExists() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        try fixture.folder.addEntry("email", project: "admin")
        #expect(fixture.read("2026-12-01.md") == "- 10:58 [Admin] email\n")
        #expect(try fixture.folder.projects().projects.map(\.name) == ["Admin"])
    }

    @Test("rejects a Project that isn't in projects.md and leaves the day file alone")
    func rejectsUnknownProject() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", Self.projectsFile)
        #expect(throws: BonkError.unknownProject("Nope")) {
            try fixture.folder.addEntry("hi", project: "Nope")
        }
        #expect(fixture.read("2026-12-01.md") == nil)
    }

    @Test("matches Project names case-insensitively and writes the listed name")
    func caseInsensitive() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", Self.projectsFile)
        try fixture.folder.addEntry("auth", project: "clientGIANT")
        #expect(fixture.read("2026-12-01.md") == "- 10:58 [ClientGiant] auth\n")
    }

    @Test("resolves an Alias to its Project")
    func alias() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", Self.projectsFile)
        try fixture.folder.addEntry("hotkey", project: "timekeeper")
        #expect(fixture.read("2026-12-01.md") == "- 10:58 [Bonk] hotkey\n")
    }

    @Test("reads repos, Aliases and archived state, and reports lines that don't parse")
    func readsProjectsFile() throws {
        let fixture = Fixture()
        fixture.write("projects.md", Self.projectsFile + "## Someday\n- \n")
        let list = try fixture.folder.projects()
        #expect(list.projects == [
            Project(name: "Admin"),
            Project(name: "ClientGiant", repos: ["~/code/clientgiant-api", "~/code/clientgiant-web"]),
            Project(name: "Bonk", repos: ["~/code/@matt-cairns/bonk"], aliases: ["Worklog", "Timekeeper"]),
            Project(name: "Old Thing", isArchived: true),
        ])
        #expect(list.unparsedLines == [
            UnparsedLine(number: 5, text: "## Someday"),
            UnparsedLine(number: 6, text: "- "),
        ])
    }

    @Test("defaults to the Project of today's latest Entry")
    func defaultsToLastUsedToday() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("projects.md", Self.projectsFile)
        fixture.write("2026-12-01.md", "- 14:10 [Bonk] hotkey\n- 10:58 [ClientGiant] auth\n")
        #expect(try fixture.folder.lastUsedProject() == "Bonk")
        try fixture.folder.addEntry("still on it")
        #expect(fixture.read("2026-12-01.md")?.hasSuffix("- 15:00 [Bonk] still on it\n") == true)
    }

    @Test("defaults to the last Project used on an earlier day when today is empty")
    func defaultsToLastUsedEarlier() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        fixture.write("projects.md", Self.projectsFile)
        fixture.write("2026-11-26.md", "- 17:00 [Bonk] older\n")
        fixture.write("2026-11-27.md", "- 10:00 [ClientGiant] friday\nnot an entry\n")
        fixture.write("notes.md", "- 23:59 [Bonk] not a day file\n")
        try fixture.folder.addEntry("monday")
        #expect(fixture.read("2026-12-01.md") == "- 09:05 [ClientGiant] monday\n")
    }

    @Test("defaults to Admin when there are no Entries yet")
    func defaultsToAdmin() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        try fixture.folder.addEntry("first")
        #expect(fixture.read("2026-12-01.md") == "- 09:05 [Admin] first\n")
    }

    @Test("puts Admin first when projects.md doesn't list it")
    func implicitAdmin() throws {
        let fixture = Fixture()
        fixture.write("projects.md", "- ClientGiant\n")
        #expect(try fixture.folder.projects().projects.map(\.name) == ["Admin", "ClientGiant"])
    }
}
