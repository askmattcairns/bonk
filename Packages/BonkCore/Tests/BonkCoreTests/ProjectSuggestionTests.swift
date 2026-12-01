import Foundation
import Testing
import BonkCore

/// 2026-12-01 is a Tuesday. The scan root is `/code`.
@Suite("Project suggestions")
struct ProjectSuggestionTests {
    let me = "me@example.com"

    func folder(_ fixture: Fixture, git: FakeGit) -> DataFolder {
        DataFolder(url: fixture.url, clock: { fixture.now }, calendar: fixture.calendar,
                   settings: Settings(scanRoot: "/code"), git: git)
    }

    @Test("a repo under the scan root with my commits today, linked to no Project, is suggested")
    func unlinkedRepo() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("projects.md", "- Bonk (repos: /code/bonk)\n")
        let git = FakeGit()
        for repo in ["/code/bonk", "/code/new-thing"] {
            git.addRepo(repo, under: "/code")
            git.setEmail(me, in: repo)
        }
        git.commit("hotkey", in: "/code/bonk", by: me, at: fixture.date("2026-12-01 10:00"))
        git.commit("first commit", in: "/code/new-thing", by: me, at: fixture.date("2026-12-01 11:00"))

        let suggestions = try folder(fixture, git: git).projectSuggestions()

        #expect(suggestions == [ProjectSuggestion(repo: "/code/new-thing", name: "new-thing", commitCount: 1)])
    }

    @Test("a repo is not suggested if any Project links it, even archived, or I made no commits to it today")
    func notSuggested() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("projects.md", "- Old (repos: /code/old/) (archived)\n")
        let git = FakeGit()
        for repo in ["/code/old", "/code/yesterday", "/code/theirs", "/code/no-email"] {
            git.addRepo(repo, under: "/code")
            git.setEmail(me, in: repo)
        }
        git.setEmail(nil, in: "/code/no-email")
        git.commit("archived work", in: "/code/old", by: me, at: fixture.date("2026-12-01 10:00"))
        git.commit("late night", in: "/code/yesterday", by: me, at: fixture.date("2026-11-30 23:30"))
        git.commit("not mine", in: "/code/theirs", by: "them@example.com", at: fixture.date("2026-12-01 10:00"))
        git.commit("anonymous", in: "/code/no-email", by: me, at: fixture.date("2026-12-01 10:00"))

        #expect(try folder(fixture, git: git).projectSuggestions().isEmpty)
    }

    @Test("a dismissed repo is never suggested again, and the dismissal is kept in the data folder")
    func dismiss() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        let git = FakeGit()
        for repo in ["/code/scratch", "/code/keep"] {
            git.addRepo(repo, under: "/code")
            git.setEmail(me, in: repo)
            git.commit("work", in: repo, by: me, at: fixture.date("2026-12-01 10:00"))
        }

        try folder(fixture, git: git).dismissSuggestion(repo: "/code/scratch")
        fixture.set("2026-12-02 12:00")
        git.commit("more work", in: "/code/scratch", by: me, at: fixture.date("2026-12-02 10:00"))
        git.commit("more work", in: "/code/keep", by: me, at: fixture.date("2026-12-02 10:00"))

        #expect(try folder(fixture, git: git).projectSuggestions().map(\.repo) == ["/code/keep"])
        #expect(fixture.read("dismissed-repos.md") == "- /code/scratch\n")
    }

    @Test("lines in dismissed-repos.md that don't parse are reported and left untouched")
    func dismissedUnparsed() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        let original = "# dismissed\n- /code/scratch\n\n-\n- ~/code/old\n"
        fixture.write("dismissed-repos.md", original)

        let dismissed = try fixture.folder.dismissedRepos()

        #expect(dismissed.repos == ["/code/scratch", "~/code/old"])
        #expect(dismissed.unparsedLines == [
            UnparsedLine(number: 1, text: "# dismissed"), UnparsedLine(number: 4, text: "-"),
        ])
        try fixture.folder.dismissSuggestion(repo: "/code/new")
        #expect(fixture.read("dismissed-repos.md") == original + "- /code/new\n")
    }

    @Test("adding a suggestion as a Project links its repo, so it isn't suggested again")
    func addAsProject() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("projects.md", "- Bonk\n")
        let git = FakeGit()
        git.addRepo("/code/new-thing", under: "/code")
        git.setEmail(me, in: "/code/new-thing")
        git.commit("first commit", in: "/code/new-thing", by: me, at: fixture.date("2026-12-01 11:00"))
        let folder = folder(fixture, git: git)

        try folder.addProject("New Thing", repos: ["/code/new-thing"])

        #expect(fixture.read("projects.md") == "- Bonk\n- New Thing (repos: /code/new-thing)\n")
        #expect(try folder.projectSuggestions().isEmpty)
    }

    @Test("adding a Project with a repo another Project links is refused, and nothing is written")
    func addAsProjectAlreadyLinked() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("projects.md", "- Bonk (repos: /code/bonk)\n")

        #expect(throws: BonkError.repoAlreadyLinked("/code/bonk", project: "Bonk")) {
            try fixture.folder.addProject("Other", repos: ["/code/bonk"])
        }
        #expect(fixture.read("projects.md") == "- Bonk (repos: /code/bonk)\n")
    }

    @Test("linking a suggestion to an existing Project means it isn't suggested again")
    func linkToProject() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        fixture.write("projects.md", "- Bonk\n")
        let git = FakeGit()
        git.addRepo("/code/bonk-site", under: "/code")
        git.setEmail(me, in: "/code/bonk-site")
        git.commit("landing page", in: "/code/bonk-site", by: me, at: fixture.date("2026-12-01 11:00"))
        let folder = folder(fixture, git: git)

        try folder.linkRepo(folder.projectSuggestions()[0].repo, to: "bonk")

        #expect(fixture.read("projects.md") == "- Bonk (repos: /code/bonk-site)\n")
        #expect(try folder.projectSuggestions().isEmpty)
    }

    @Test("without a git history, or with a missing scan root, there are no suggestions")
    func nothingToScan() throws {
        let fixture = Fixture(now: "2026-12-01 12:00")
        #expect(try fixture.folder.projectSuggestions().isEmpty)
        #expect(try folder(fixture, git: FakeGit()).projectSuggestions().isEmpty)
    }
}
