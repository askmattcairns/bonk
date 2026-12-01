import Foundation
import Testing
import BonkCore

/// A fake git history: commits per repo path, each with its author email.
final class FakeGit: GitHistory, @unchecked Sendable {
    struct Stored {
        let author: String
        let commit: Commit
    }

    private let lock = NSLock()
    private var emails: [String: String] = [:]
    private var stored: [String: [Stored]] = [:]
    private var broken: Set<String> = []
    private var repos: [String: [String]] = [:]

    func setEmail(_ email: String?, in repo: String) {
        lock.withLock { emails[repo] = email }
    }

    func commit(_ subject: String, in repo: String, by author: String, at date: Date) {
        lock.withLock {
            stored[repo, default: []].append(
                Stored(author: author, commit: Commit(hash: UUID().uuidString, date: date, subject: subject)))
        }
    }

    /// Makes `repo` one of the repos found under `root`.
    func addRepo(_ repo: String, under root: String) {
        lock.withLock { repos[root, default: []].append(repo) }
    }

    func breakRepo(_ repo: String) {
        _ = lock.withLock { broken.insert(repo) }
    }

    func authorEmail(in repo: URL) -> String? {
        lock.withLock { emails[repo.path] }
    }

    func commits(in repo: URL, author: String, during period: DateInterval) throws -> [Commit] {
        try lock.withLock {
            if broken.contains(repo.path) { throw CocoaError(.fileNoSuchFile) }
            return (stored[repo.path] ?? [])
                .filter { $0.author == author && period.contains($0.commit.date) }
                .map(\.commit)
        }
    }

    func repositories(under root: URL) throws -> [URL] {
        lock.withLock { (repos[root.path] ?? []).map { URL(fileURLWithPath: $0) } }
    }
}

extension Fixture {
    func folder(git: FakeGit) -> DataFolder {
        DataFolder(url: url, clock: { [self] in now }, calendar: calendar, git: git)
    }
}

/// 2026-12-01 is a Tuesday. Work hours are 09:00–17:30.
@Suite("Hints")
struct HintsTests {
    let me = "me@example.com"
    let teammate = "them@example.com"

    @Test("a Bonk shows my commits in linked repos since the last Entry, grouped by Project")
    func sinceLastEntry() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("projects.md", "- ClientGiant (repos: /code/cg-api, /code/cg-web)\n- Bonk (repos: /code/bonk)\n- Quiet\n")
        fixture.write("2026-12-01.md", "- 10:00 [Admin] email\n")
        let git = FakeGit()
        for repo in ["/code/cg-api", "/code/cg-web", "/code/bonk"] { git.setEmail(me, in: repo) }
        git.commit("before the last Entry", in: "/code/cg-api", by: me, at: fixture.date("2026-12-01 09:45"))
        git.commit("fix redirect", in: "/code/cg-api", by: me, at: fixture.date("2026-12-01 11:30"))
        git.commit("teammate's work", in: "/code/cg-api", by: teammate, at: fixture.date("2026-12-01 11:00"))
        git.commit("add login page", in: "/code/cg-web", by: me, at: fixture.date("2026-12-01 10:15"))
        git.commit("hotkey", in: "/code/bonk", by: me, at: fixture.date("2026-12-01 10:30"))

        let hints = try fixture.folder(git: git).hintsSinceLastEntry()

        #expect(hints.map(\.project) == ["ClientGiant", "Bonk"])
        #expect(hints[0].commits.map(\.subject) == ["add login page", "fix redirect"])
        #expect(hints[1].commits.map(\.subject) == ["hotkey"])
    }

    @Test("the Review shows the day's Hints, whole day, and never adds an Entry")
    func review() throws {
        let fixture = Fixture(now: "2026-12-02 09:00")
        fixture.write("projects.md", "- Bonk (repos: /code/bonk)\n")
        fixture.write("2026-12-01.md", "- 17:00 [Bonk] menu (end)\n")
        let git = FakeGit()
        git.setEmail(me, in: "/code/bonk")
        git.commit("the day before", in: "/code/bonk", by: me, at: fixture.date("2026-11-30 23:59"))
        git.commit("early start", in: "/code/bonk", by: me, at: fixture.date("2026-12-01 07:10"))
        git.commit("late fix", in: "/code/bonk", by: me, at: fixture.date("2026-12-01 22:40"))
        git.commit("next morning", in: "/code/bonk", by: me, at: fixture.date("2026-12-02 08:30"))

        let review = try fixture.folder(git: git).review(of: Day(year: 2026, month: 12, day: 1))

        #expect(review.hints.map(\.project) == ["Bonk"])
        #expect(review.hints.first?.commits.map(\.subject) == ["early start", "late fix"])
        #expect(fixture.read("2026-12-01.md") == "- 17:00 [Bonk] menu (end)\n")
    }

    @Test("a repo with no author email, or that can't be read, gives no Hints; other repos still do")
    func unreadableRepos() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("projects.md", "- Bonk (repos: /code/no-email, /code/gone, /code/bonk)\n")
        let git = FakeGit()
        git.setEmail(me, in: "/code/gone")
        git.setEmail(me, in: "/code/bonk")
        git.breakRepo("/code/gone")
        git.commit("anonymous", in: "/code/no-email", by: me, at: fixture.date("2026-12-01 10:00"))
        git.commit("hotkey", in: "/code/bonk", by: me, at: fixture.date("2026-12-01 10:30"))

        let hints = try fixture.folder(git: git).hintsSinceLastEntry()

        #expect(hints.map(\.project) == ["Bonk"])
        #expect(hints.first?.commits.map(\.subject) == ["hotkey"])
    }

    @Test("without a git history there are no Hints")
    func noGit() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("projects.md", "- Bonk (repos: /code/bonk)\n")
        #expect(try fixture.folder.hintsSinceLastEntry().isEmpty)
    }
}
