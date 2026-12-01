import Foundation

/// One commit, as a git history adapter reports it.
public struct Commit: Hashable, Sendable {
    public let hash: String
    /// When it was committed (the committer date).
    public let date: Date
    /// The first line of its message.
    public let subject: String

    public init(hash: String, date: Date, subject: String) {
        self.hash = hash
        self.date = date
        self.subject = subject
    }
}

/// Where BonkCore reads git activity. The real adapter (`GitLog` in BonkGit) shells
/// out to `git`; tests use a fake.
///
/// Whose commits count is BonkCore's call: it asks the adapter for the user's
/// author email in each repo, then for that author's commits.
public protocol GitHistory: Sendable {
    /// The user's git author email in `repo`: `git config user.email` there, so a
    /// repo's own setting wins over the global one. Nil if unset or not a repo.
    func authorEmail(in repo: URL) -> String?

    /// Commits in `repo` (any branch, no merges) whose author email is `author`
    /// (case-insensitive) and whose commit date falls in `period`, oldest first.
    func commits(in repo: URL, author: String, during period: DateInterval) throws -> [Commit]

    /// The git repos under `root`, for Project suggestions. A repo's own
    /// subfolders are not searched.
    func repositories(under root: URL) throws -> [URL]
}

/// A Project's Hints: the user's commits in its linked repos, oldest first.
/// Shown to jog the memory; a Hint never becomes an Entry.
public struct ProjectHints: Hashable, Sendable {
    /// The Project's listed name.
    public let project: String
    public let commits: [Commit]

    public init(project: String, commits: [Commit]) {
        self.project = project
        self.commits = commits
    }
}

extension DataFolder {
    /// Hints for the time the next Entry covers (see `sinceLastEntry()`), up to now.
    /// Empty without a git history.
    public func hintsSinceLastEntry() throws -> [ProjectHints] {
        let now = clock()
        guard let since = coverageStart(of: try today()) else { return [] }
        let start = calendar.date(byAdding: .minute, value: since.minutes, to: calendar.startOfDay(for: now)) ?? now
        return try hints(during: DateInterval(start: min(start, now), end: now))
    }

    /// The user's commits during `period` in each Project's linked repos, in
    /// `projects.md` order; Projects with none are left out.
    ///
    /// Commits are filtered to the user's git author email in each repo (see
    /// `GitHistory.authorEmail(in:)`); a repo with no email, or that can't be read,
    /// gives no Hints. A leading `~` in a repo path is the home folder.
    public func hints(during period: DateInterval) throws -> [ProjectHints] {
        guard let git else { return [] }
        return try projects().projects.compactMap { project in
            let commits = project.repos.flatMap { myCommits(in: Self.repoURL($0), during: period, git: git) }
            guard !commits.isEmpty else { return nil }
            return ProjectHints(project: project.name, commits: commits.sorted { $0.date < $1.date })
        }
    }

    /// My commits in `repo` during `period`: those by my author email there. None
    /// if the repo has no email or can't be read.
    func myCommits(in repo: URL, during period: DateInterval, git: any GitHistory) -> [Commit] {
        guard let author = git.authorEmail(in: repo) else { return [] }
        return (try? git.commits(in: repo, author: author, during: period)) ?? []
    }

    static func repoURL(_ path: String) -> URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }
}
