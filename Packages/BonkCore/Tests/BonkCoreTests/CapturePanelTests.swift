import Foundation
import Testing
import BonkCore

@Suite("Edit day")
struct EditDayTests {
    @Test("gives today's day file, creating it empty so an editor can open it")
    func createsMissingDayFile() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        let url = try fixture.folder.todayFile()
        #expect(url.lastPathComponent == "2026-12-01.md")
        #expect(url.deletingLastPathComponent().standardizedFileURL == fixture.url.standardizedFileURL)
        #expect(fixture.read("2026-12-01.md") == "")
    }

    @Test("leaves an existing day file untouched")
    func keepsExistingDayFile() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("2026-12-01.md", "- 09:00 [Admin] email\n")
        _ = try fixture.folder.todayFile()
        #expect(fixture.read("2026-12-01.md") == "- 09:00 [Admin] email\n")
    }
}

@Suite("Project picker filter")
struct ProjectFilterTests {
    let fixture: Fixture = {
        let fixture = Fixture()
        fixture.write("projects.md", """
            - ClientGiant (aliases: CG)
            - Bonk
            - Acme Billing

            """)
        return fixture
    }()

    @Test("an empty query lists every Project in file order, Admin first")
    func emptyQuery() throws {
        #expect(try fixture.folder.projects().matching("").map(\.name)
            == ["Admin", "ClientGiant", "Bonk", "Acme Billing"])
    }

    @Test("ranks name prefixes before other matches, ignoring case")
    func prefixFirst() throws {
        #expect(try fixture.folder.projects().matching("b").map(\.name) == ["Bonk", "Acme Billing"])
        #expect(try fixture.folder.projects().matching("a").map(\.name)
            == ["Admin", "Acme Billing", "ClientGiant"])
    }

    @Test("matches Aliases")
    func aliases() throws {
        #expect(try fixture.folder.projects().matching("cg").map(\.name) == ["ClientGiant"])
    }

    @Test("matches nothing when no Project contains the query")
    func noMatch() throws {
        #expect(try fixture.folder.projects().matching("zz").isEmpty)
    }
}
