import Foundation

/// A git repo under the scan root that the user committed to today but that no
/// Project links: Bonk offers to add it as a Project or link it to one.
public struct ProjectSuggestion: Hashable, Sendable {
    /// The repo path as it would be written in `projects.md` (`~` for the home folder).
    public let repo: String
    /// The proposed Project name: the repo's folder name.
    public let name: String
    /// How many commits the user made to it today.
    public let commitCount: Int

    public init(repo: String, name: String, commitCount: Int) {
        self.repo = repo
        self.name = name
        self.commitCount = commitCount
    }
}

/// The dismissed Project suggestions as read from `dismissed-repos.md`, in file order.
public struct DismissedRepos: Sendable {
    /// Repo paths as written (`~` for the home folder).
    public let repos: [String]
    public let unparsedLines: [UnparsedLine]
}

/// `dismissed-repos.md`: one `- <repo path>` line per dismissed Project suggestion.
/// It lives in the data folder beside `projects.md`, so a dismissal is kept like a
/// link is, and other Macs syncing the folder agree.
enum DismissedReposFile {
    static let name = "dismissed-repos.md"

    static func parse(_ lines: [String]) -> DismissedRepos {
        let parsed = parseLines(lines, path(from:))
        return DismissedRepos(repos: parsed.records, unparsedLines: parsed.unparsed)
    }

    static func path(from line: String) -> String? {
        guard line.hasPrefix("- ") else { return nil }
        let path = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
        return path.isEmpty ? nil : path
    }
}

extension DataFolder {
    /// Repos under the scan root with the user's commits today that no Project
    /// links (archived Projects included) and that weren't dismissed, in path
    /// order. Empty without a git history or if the scan root can't be read.
    ///
    /// The user accepts one with `addProject(_:repos:)` or `linkRepo(_:to:)`, or
    /// turns it down for good with `dismissSuggestion(repo:)`.
    public func projectSuggestions() throws -> [ProjectSuggestion] {
        guard let git else { return [] }
        let now = clock()
        let today = DateInterval(start: calendar.startOfDay(for: now), end: now)
        let linked = try projects().projects.flatMap(\.repos)
        let skipped = Set((linked + (try dismissedRepos().repos)).map(Self.normalizedRepoPath))
        let repos = (try? git.repositories(under: Self.repoURL(settings.scanRoot))) ?? []
        return repos.compactMap { repo in
            let path = repo.standardizedFileURL.path
            guard !skipped.contains(path), let author = git.authorEmail(in: repo),
                  let commits = try? git.commits(in: repo, author: author, during: today),
                  !commits.isEmpty else { return nil }
            return ProjectSuggestion(
                repo: (path as NSString).abbreviatingWithTildeInPath,
                name: repo.lastPathComponent,
                commitCount: commits.count)
        }
    }

    /// The dismissed Project suggestions, read fresh from `dismissed-repos.md`;
    /// empty if the file doesn't exist. Lines that don't parse are reported, and kept.
    public func dismissedRepos() throws -> DismissedRepos {
        DismissedReposFile.parse(try file(DismissedReposFile.name).lines())
    }

    /// Turns a Project suggestion down for good: `repo` is added to
    /// `dismissed-repos.md` and never suggested again. Dismissing twice changes nothing.
    public func dismissSuggestion(repo: String) throws {
        let path = Self.normalizedRepoPath(repo)
        guard !(try dismissedRepos().repos.map(Self.normalizedRepoPath).contains(path)) else { return }
        try file(DismissedReposFile.name).append("- \(repo.trimmingCharacters(in: .whitespaces))")
    }

    /// A repo path with `~` expanded and any trailing `/` or `.` parts removed, for comparing.
    static func normalizedRepoPath(_ path: String) -> String {
        repoURL(path.trimmingCharacters(in: .whitespaces)).standardizedFileURL.path
    }
}
