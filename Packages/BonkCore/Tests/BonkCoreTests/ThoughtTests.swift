import Foundation
import Testing
import BonkCore

@Suite("Adding a Thought")
struct AddThoughtTests {
    @Test("appends a Kept Thought with its Project and capture date to inbox.md")
    func appendsWithProject() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", "- ClientGiant\n")
        try fixture.folder.addThought("retry logic for webhooks", project: "ClientGiant")
        #expect(fixture.read("inbox.md") == "- [ ] retry logic for webhooks [ClientGiant] (2026-12-01)\n")
    }

    @Test("leaves out the Project when there is none")
    func withoutProject() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        try fixture.folder.addThought("book dentist")
        #expect(fixture.read("inbox.md") == "- [ ] book dentist (2026-12-01)\n")
    }

    @Test("records the listed name when given an Alias, ignoring case")
    func aliasResolves() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", "- ClientGiant (aliases: CG)\n")
        try fixture.folder.addThought("retry logic", project: "cg")
        #expect(fixture.read("inbox.md") == "- [ ] retry logic [ClientGiant] (2026-12-01)\n")
    }

    @Test("refuses an unknown Project and writes nothing")
    func unknownProject() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        #expect(throws: BonkError.unknownProject("Nope")) {
            try fixture.folder.addThought("x", project: "Nope")
        }
        #expect(fixture.read("inbox.md") == nil)
    }

    @Test("refuses an Archived Project and writes nothing")
    func archivedProject() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", "- Old (archived)\n")
        #expect(throws: BonkError.archivedProject("Old")) {
            try fixture.folder.addThought("x", project: "old")
        }
        #expect(fixture.read("inbox.md") == nil)
    }

    @Test("refuses blank text and writes nothing")
    func blankText() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        #expect(throws: BonkError.emptyThought) {
            try fixture.folder.addThought("   ")
        }
        #expect(fixture.read("inbox.md") == nil)
    }

    @Test("keeps a hand edit made to inbox.md between two Thoughts")
    func reReadsBeforeWriting() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        try fixture.folder.addThought("one")
        fixture.write("inbox.md", "- [x] one (done 2026-12-01)\nscribble")
        try fixture.folder.addThought("two")
        #expect(fixture.read("inbox.md") == """
            - [x] one (done 2026-12-01)
            scribble
            - [ ] two (2026-12-01)

            """)
    }
}

@Suite("Reading the Inbox")
struct InboxTests {
    @Test("reads Kept, Done and Dropped Thoughts in file order")
    func readsAllStates() throws {
        let fixture = Fixture()
        fixture.write("inbox.md", """
            - [ ] retry logic for webhooks [ClientGiant] (2026-12-01)
            - [x] book dentist (done 2026-12-02)
            - [-] rewrite in Rust (dropped 2026-12-03)

            """)
        let inbox = try fixture.folder.inbox()
        #expect(inbox.thoughts == [
            Thought(text: "retry logic for webhooks", project: "ClientGiant",
                    state: .kept(captured: Day(year: 2026, month: 12, day: 1))),
            Thought(text: "book dentist", state: .done(on: Day(year: 2026, month: 12, day: 2))),
            Thought(text: "rewrite in Rust", state: .dropped(on: Day(year: 2026, month: 12, day: 3))),
        ])
        #expect(inbox.unparsedLines.isEmpty)
    }

    @Test("lists only the Kept Thoughts as kept")
    func keptOnly() throws {
        let fixture = Fixture()
        fixture.write("inbox.md", """
            - [ ] one (2026-12-01)
            - [x] two (done 2026-12-02)
            - [ ] three [Bonk] (2026-12-02)
            - [-] four (dropped 2026-12-02)

            """)
        #expect(try fixture.folder.inbox().kept.map(\.text) == ["one", "three"])
    }

    @Test("an Inbox that doesn't exist yet is empty")
    func missingFile() throws {
        let inbox = try Fixture().folder.inbox()
        #expect(inbox.thoughts.isEmpty)
        #expect(inbox.unparsedLines.isEmpty)
    }

    @Test("reports lines it can't read, skipping blanks, and leaves the file untouched")
    func unparsed() throws {
        let fixture = Fixture()
        let text = """
            # Inbox

            - [ ] fine (2026-12-01)
            - [x] done without a date
            - [ ] mismatched state (done 2026-12-01)
            - [?] odd box (2026-12-01)
            - [ ] bad date (2026-13-01)

            """
        fixture.write("inbox.md", text)
        let inbox = try fixture.folder.inbox()
        #expect(inbox.thoughts.map(\.text) == ["fine"])
        #expect(inbox.unparsedLines.map(\.number) == [1, 4, 5, 6, 7])
        #expect(fixture.read("inbox.md") == text)
    }

    @Test("a Thought written by addThought reads back the same")
    func roundTrip() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", "- Bonk\n")
        let added = [
            try fixture.folder.addThought("look at [brackets] in text", project: "Bonk"),
            try fixture.folder.addThought("no project (yet)"),
        ]
        #expect(try fixture.folder.inbox().thoughts == added)
    }
}
