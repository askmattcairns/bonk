import Foundation
import Testing
import BonkCore

@Suite("Triage of the day's Thoughts")
struct TriageTests {
    let tuesday = Day(year: 2026, month: 12, day: 1)

    @Test("the Review lists the Thoughts captured that day, and those triaged that day, in file order")
    func reviewListsDaysThoughts() throws {
        let fixture = Fixture(now: "2026-12-01 18:00")
        fixture.write("inbox.md", """
            - [ ] older (2026-11-30)
            - [ ] retry logic [ClientGiant] (2026-12-01)
            - [x] book dentist (done 2026-12-01)
            - [-] old idea (dropped 2026-11-30)
            - [ ] later today (2026-12-01)

            """)
        let review = try fixture.folder.review(of: tuesday)
        #expect(review.thoughts.map(\.description) == [
            "retry logic [ClientGiant] (2026-12-01)",
            "book dentist (done 2026-12-01)",
            "later today (2026-12-01)",
        ])
    }

    @Test("marking a Thought Done rewrites only its line, dated the day it was triaged")
    func markDone() throws {
        let fixture = Fixture(now: "2026-12-02 09:15")
        fixture.write("inbox.md", """
            # Inbox
            - [ ] retry logic [ClientGiant] (2026-12-01)
            scribble
            - [ ] book dentist (2026-12-01)
            """)
        let thought = try fixture.folder.review(of: tuesday).thoughts[1]
        let done = try fixture.folder.triage(thought, as: .done)
        #expect(done == Thought(text: "book dentist", state: .done(on: Day(year: 2026, month: 12, day: 2))))
        #expect(fixture.read("inbox.md") == """
            # Inbox
            - [ ] retry logic [ClientGiant] (2026-12-01)
            scribble
            - [x] book dentist (done 2026-12-02)
            """)
    }

    @Test("marking a Thought Dropped writes it dropped, and the Inbox then holds only Kept Thoughts")
    func markDropped() throws {
        let fixture = Fixture(now: "2026-12-01 17:40")
        try fixture.folder.addThought("rewrite in Rust")
        try fixture.folder.addThought("book dentist")
        try fixture.folder.addThought("retry logic")
        let thoughts = try fixture.folder.review(of: tuesday).thoughts
        try fixture.folder.triage(thoughts[0], as: .dropped)
        try fixture.folder.triage(thoughts[1], as: .done)
        #expect(fixture.read("inbox.md") == """
            - [-] rewrite in Rust (dropped 2026-12-01)
            - [x] book dentist (done 2026-12-01)
            - [ ] retry logic (2026-12-01)

            """)
        #expect(try fixture.folder.inbox().kept.map(\.text) == ["retry logic"])
    }

    @Test("re-reads inbox.md before writing, keeping edits made since the Review was read")
    func reReadsBeforeWriting() throws {
        let fixture = Fixture(now: "2026-12-01 17:40")
        try fixture.folder.addThought("one")
        try fixture.folder.addThought("two")
        let thoughts = try fixture.folder.review(of: tuesday).thoughts
        fixture.write("inbox.md", "- [ ] zero (2026-11-30)\n- [ ] one (2026-12-01)\nnote to self\n- [ ] two (2026-12-01)\n")
        try fixture.folder.triage(thoughts[1], as: .done)
        #expect(fixture.read("inbox.md") ==
            "- [ ] zero (2026-11-30)\n- [ ] one (2026-12-01)\nnote to self\n- [x] two (done 2026-12-01)\n")
    }

    @Test("refuses a Thought whose line has changed since it was read, and writes nothing")
    func thoughtGone() throws {
        let fixture = Fixture(now: "2026-12-01 17:40")
        try fixture.folder.addThought("one")
        let thought = try fixture.folder.review(of: tuesday).thoughts[0]
        fixture.write("inbox.md", "- [x] one (done 2026-12-01)\n")
        #expect(throws: BonkError.thoughtNotFound("one")) {
            try fixture.folder.triage(thought, as: .dropped)
        }
        #expect(fixture.read("inbox.md") == "- [x] one (done 2026-12-01)\n")
    }

    @Test("marking a triaged Thought Kept puts it back in the Inbox; Kept as it is changes nothing")
    func markKept() throws {
        let fixture = Fixture(now: "2026-12-01 17:40")
        fixture.write("inbox.md", "- [x] one [Bonk] (done 2026-12-01)\n- [ ] two (2026-12-01)")
        let thoughts = try fixture.folder.review(of: tuesday).thoughts
        #expect(try fixture.folder.triage(thoughts[0], as: .kept).isKept)
        try fixture.folder.triage(thoughts[1], as: .kept)
        #expect(fixture.read("inbox.md") == "- [ ] one [Bonk] (2026-12-01)\n- [ ] two (2026-12-01)")
    }
}
