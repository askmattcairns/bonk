import BonkCore
import Foundation

/// The real git history adapter: shells out to `git`.
///
/// The user's author email in a repo is `git config user.email` run in that repo,
/// so a repo's own setting wins and the global `~/.gitconfig` is the fallback.
public struct GitLog: GitHistory {
    /// How deep `repositories(under:)` looks below the root, e.g. `~/code/org/repo` is 2.
    public static let scanDepth = 4

    let git: URL
    let environment: [String: String]

    /// - Parameters:
    ///   - git: the `git` executable.
    ///   - environment: added to this process's environment for each `git` run
    ///     (tests point `GIT_CONFIG_GLOBAL` at their own file).
    public init(git: URL = URL(fileURLWithPath: "/usr/bin/git"), environment: [String: String] = [:]) {
        self.git = git
        self.environment = environment
    }

    public func authorEmail(in repo: URL) -> String? {
        guard let output = try? run(["config", "user.email"], in: repo) else { return nil }
        let email = output.trimmingCharacters(in: .whitespacesAndNewlines)
        return email.isEmpty ? nil : email
    }

    public func commits(in repo: URL, author: String, during period: DateInterval) throws -> [Commit] {
        // `--since`/`--until` narrow by committer date (a minute wider, as git's date
        // parsing is coarse); the exact range and the author are checked here.
        let iso = Date.ISO8601FormatStyle()
        let output = try run([
            "log", "--all", "--no-merges",
            "--since=\(period.start.addingTimeInterval(-60).formatted(iso))",
            "--until=\(period.end.addingTimeInterval(60).formatted(iso))",
            "--format=%H%x1f%ct%x1f%ae%x1f%s%x1e",
        ], in: repo)
        return output.split(separator: "\u{1e}").compactMap { record -> Commit? in
            let fields = record.trimmingCharacters(in: .newlines).split(separator: "\u{1f}", omittingEmptySubsequences: false)
            guard fields.count == 4, let seconds = TimeInterval(fields[1]),
                  fields[2].caseInsensitiveCompare(author) == .orderedSame else { return nil }
            let date = Date(timeIntervalSince1970: seconds)
            guard date >= period.start, date < period.end else { return nil }
            return Commit(hash: String(fields[0]), date: date, subject: String(fields[3]))
        }
        .sorted { $0.date < $1.date }
    }

    public func repositories(under root: URL) throws -> [URL] {
        var repos: [URL] = []
        func visit(_ folder: URL, depth: Int) {
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent(".git").path) {
                repos.append(folder)
                return
            }
            guard depth < Self.scanDepth,
                  let children = try? FileManager.default.contentsOfDirectory(
                      at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                      options: [.skipsHiddenFiles]) else { return }
            for child in children {
                let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isDirectory == true, values?.isSymbolicLink != true,
                      child.lastPathComponent != "node_modules" else { continue }
                visit(child, depth: depth + 1)
            }
        }
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: root.path])
        }
        visit(root, depth: 0)
        return repos.sorted { $0.path < $1.path }
    }

    /// Runs `git -C repo …` and returns its output; throws if git fails.
    private func run(_ arguments: [String], in repo: URL) throws -> String {
        let process = Process()
        process.executableURL = git
        process.arguments = ["-C", repo.path] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw GitError(arguments: arguments, repo: repo, status: process.terminationStatus) }
        return String(decoding: data, as: UTF8.self)
    }
}

/// A `git` run that failed, e.g. the folder isn't a repo.
public struct GitError: Error, CustomStringConvertible {
    public let arguments: [String]
    public let repo: URL
    public let status: Int32

    public var description: String {
        "git \(arguments.first ?? "") failed in \(repo.path) (exit \(status))"
    }
}
