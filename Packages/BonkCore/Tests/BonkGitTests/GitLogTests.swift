import BonkCore
import BonkGit
import Foundation
import Testing

/// Throwaway git repos in a temporary folder, with git's user and system config
/// shut out so the tests don't depend on the machine they run on.
final class Sandbox {
    let root: URL
    /// A stand-in for `~/.gitconfig`.
    let globalConfig: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("bonk-git-tests-\(UUID().uuidString)", isDirectory: true)
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        globalConfig = root.appendingPathComponent("gitconfig")
        try Data().write(to: globalConfig)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    var environment: [String: String] {
        ["GIT_CONFIG_GLOBAL": globalConfig.path, "GIT_CONFIG_NOSYSTEM": "1"]
    }

    /// The adapter under test, reading this sandbox's config.
    var gitLog: GitLog { GitLog(environment: environment) }

    /// Creates an empty repo at `path` under the root.
    @discardableResult
    func repo(_ path: String, email: String? = nil) throws -> URL {
        let url = root.appendingPathComponent(path, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try git(["init", "-q"], in: url)
        if let email { try git(["config", "user.email", email], in: url) }
        return url
    }

    /// An empty commit by `author`, committed at `date` (ISO 8601).
    func commit(_ subject: String, in repo: URL, by author: String, at date: String) throws {
        try git(["commit", "-q", "--allow-empty", "-m", subject], in: repo, extra: [
            "GIT_AUTHOR_NAME": "Someone", "GIT_AUTHOR_EMAIL": author, "GIT_AUTHOR_DATE": date,
            "GIT_COMMITTER_NAME": "Someone", "GIT_COMMITTER_EMAIL": author, "GIT_COMMITTER_DATE": date,
        ])
    }

    func git(_ arguments: [String], in repo: URL, extra: [String: String] = [:]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", repo.path] + arguments
        process.environment = ProcessInfo.processInfo.environment
            .merging(environment) { $1 }.merging(extra) { $1 }
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
    }

    static func date(_ text: String) -> Date {
        try! Date(text, strategy: .iso8601)
    }
}

@Suite("The git history adapter")
struct GitLogTests {
    let me = "me@example.com"

    @Test("reads my commits in a repo during a time range, oldest first")
    func commitsByAuthorInRange() throws {
        let sandbox = try Sandbox()
        let repo = try sandbox.repo("bonk")
        try sandbox.commit("before", in: repo, by: me, at: "2026-12-01T08:59:00Z")
        try sandbox.commit("first", in: repo, by: me, at: "2026-12-01T09:00:00Z")
        try sandbox.commit("teammate", in: repo, by: "them@example.com", at: "2026-12-01T10:00:00Z")
        try sandbox.commit("second", in: repo, by: "ME@example.com", at: "2026-12-01T11:00:00Z")
        try sandbox.commit("after", in: repo, by: me, at: "2026-12-01T12:00:00Z")

        let period = DateInterval(start: Sandbox.date("2026-12-01T09:00:00Z"), end: Sandbox.date("2026-12-01T12:00:00Z"))
        let commits = try sandbox.gitLog.commits(in: repo, author: me, during: period)

        #expect(commits.map(\.subject) == ["first", "second"])
        #expect(commits.first?.date == Sandbox.date("2026-12-01T09:00:00Z"))
        #expect(commits.allSatisfy { $0.hash.count == 40 })
    }

    @Test("my author email is the repo's user.email, falling back to the global one")
    func authorEmail() throws {
        let sandbox = try Sandbox()
        let own = try sandbox.repo("own", email: "work@example.com")
        let plain = try sandbox.repo("plain")
        #expect(sandbox.gitLog.authorEmail(in: plain) == nil)

        try "[user]\n\temail = me@example.com\n".write(to: sandbox.globalConfig, atomically: true, encoding: .utf8)
        #expect(sandbox.gitLog.authorEmail(in: own) == "work@example.com")
        #expect(sandbox.gitLog.authorEmail(in: plain) == "me@example.com")
    }

    @Test("reads commits on every branch, not just the one checked out")
    func allBranches() throws {
        let sandbox = try Sandbox()
        let repo = try sandbox.repo("bonk")
        try sandbox.commit("on main", in: repo, by: me, at: "2026-12-01T09:00:00Z")
        try sandbox.git(["checkout", "-q", "-b", "feature"], in: repo)
        try sandbox.commit("on feature", in: repo, by: me, at: "2026-12-01T10:00:00Z")
        try sandbox.git(["checkout", "-q", "-"], in: repo)

        let day = DateInterval(start: Sandbox.date("2026-12-01T00:00:00Z"), duration: 86_400)
        #expect(try sandbox.gitLog.commits(in: repo, author: me, during: day).map(\.subject) == ["on main", "on feature"])
    }

    @Test("a repo with no commits gives none; a folder that isn't a repo is an error")
    func emptyAndMissing() throws {
        let sandbox = try Sandbox()
        let empty = try sandbox.repo("empty")
        let day = DateInterval(start: Sandbox.date("2026-12-01T00:00:00Z"), duration: 86_400)
        #expect(try sandbox.gitLog.commits(in: empty, author: me, during: day).isEmpty)
        #expect(throws: (any Error).self) {
            try sandbox.gitLog.commits(in: sandbox.root.appendingPathComponent("nowhere"), author: me, during: day)
        }
    }

    @Test("finds the repos under a root, without looking inside a repo")
    func repositories() throws {
        let sandbox = try Sandbox()
        let code = sandbox.root.appendingPathComponent("code")
        try sandbox.repo("code/bonk")
        try sandbox.repo("code/bonk/vendor/inner")
        try sandbox.repo("code/@org/api")
        try sandbox.repo("code/.hidden/secret")
        try FileManager.default.createDirectory(
            at: code.appendingPathComponent("notes"), withIntermediateDirectories: true)

        let repos = try sandbox.gitLog.repositories(under: code)

        let expected = ["@org/api", "bonk"].map { code.appendingPathComponent($0) }
        #expect(repos.map { $0.resolvingSymlinksInPath().path } == expected.map { $0.resolvingSymlinksInPath().path })
    }

    @Test("through the data folder: repos under the scan root with my commits today and no Project are suggested")
    func suggestionsEndToEnd() throws {
        let sandbox = try Sandbox()
        let code = sandbox.root.appendingPathComponent("code")
        let linked = try sandbox.repo("code/bonk", email: me)
        let fresh = try sandbox.repo("code/@org/fresh", email: me)
        let old = try sandbox.repo("code/old", email: me)
        let theirs = try sandbox.repo("code/theirs", email: me)
        try sandbox.commit("linked work", in: linked, by: me, at: "2026-12-01T09:30:00Z")
        try sandbox.commit("new work", in: fresh, by: me, at: "2026-12-01T10:00:00Z")
        try sandbox.commit("more new work", in: fresh, by: me, at: "2026-12-01T10:30:00Z")
        try sandbox.commit("last week", in: old, by: me, at: "2026-11-24T10:00:00Z")
        try sandbox.commit("not mine", in: theirs, by: "them@example.com", at: "2026-12-01T10:00:00Z")
        let data = sandbox.root.appendingPathComponent("data", isDirectory: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try "- Bonk (repos: \(linked.path))\n".write(
            to: data.appendingPathComponent("projects.md"), atomically: true, encoding: .utf8)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let folder = DataFolder(
            url: data, clock: { Sandbox.date("2026-12-01T11:00:00Z") }, calendar: calendar,
            settings: Settings(scanRoot: code.path), git: sandbox.gitLog)

        let suggestions = try folder.projectSuggestions()

        #expect(suggestions.map(\.name) == ["fresh"])
        #expect(suggestions.first?.commitCount == 2)
        #expect(suggestions.first.map { URL(fileURLWithPath: $0.repo).resolvingSymlinksInPath().path }
                == fresh.resolvingSymlinksInPath().path)
    }

    @Test("through the data folder: a Bonk shows only my commits in a linked repo, by its user.email")
    func hintsEndToEnd() throws {
        let sandbox = try Sandbox()
        let repo = try sandbox.repo("bonk", email: me)
        try sandbox.commit("mine", in: repo, by: me, at: "2026-12-01T10:30:00Z")
        try sandbox.commit("theirs", in: repo, by: "them@example.com", at: "2026-12-01T10:45:00Z")
        let data = sandbox.root.appendingPathComponent("data", isDirectory: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try "- Bonk (repos: \(repo.path))\n".write(
            to: data.appendingPathComponent("projects.md"), atomically: true, encoding: .utf8)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let folder = DataFolder(
            url: data, clock: { Sandbox.date("2026-12-01T11:00:00Z") }, calendar: calendar, git: sandbox.gitLog)

        let hints = try folder.hintsSinceLastEntry()

        #expect(hints.map(\.project) == ["Bonk"])
        #expect(hints.first?.commits.map(\.subject) == ["mine"])
        #expect(try folder.today().entries.isEmpty)
    }
}
