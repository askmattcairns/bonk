import Foundation

/// A named body of work, listed by hand in `projects.md`.
/// Written `- Name (repos: a, b) (aliases: Old) (archived)`; the annotations are optional.
public struct Project: Hashable, Sendable {
    /// The always-present Project for non-project work.
    public static let adminName = "Admin"

    public let name: String
    public let repos: [String]
    public let aliases: [String]
    public let isArchived: Bool

    public init(name: String, repos: [String] = [], aliases: [String] = [], isArchived: Bool = false) {
        self.name = name
        self.repos = repos
        self.aliases = aliases
        self.isArchived = isArchived
    }

    /// Whether `name` is this Project's name or one of its Aliases, ignoring case.
    func answers(to name: String) -> Bool {
        ([self.name] + aliases).contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }
}

/// The Project list as read from `projects.md`. Admin is always present.
public struct ProjectList: Sendable {
    public let projects: [Project]
    public let unparsedLines: [UnparsedLine]

    /// The Project that `name` (or an Alias) refers to, matched case-insensitively.
    public func project(named name: String) -> Project? {
        projects.first { $0.answers(to: name) }
    }
}

/// Reading the `projects.md` format.
enum ProjectsFile {
    static let name = "projects.md"
    nonisolated(unsafe) private static let listAnnotation = /\s*\((repos|aliases):([^()]*)\)$/
    nonisolated(unsafe) private static let archivedAnnotation = /\s*\(archived\)$/

    static func parse(_ lines: [String]) -> ProjectList {
        var projects: [Project] = []
        var unparsed: [UnparsedLine] = []
        for (index, line) in lines.enumerated() {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if let project = project(from: line) {
                projects.append(project)
            } else {
                unparsed.append(UnparsedLine(number: index + 1, text: line))
            }
        }
        if !projects.contains(where: { $0.answers(to: Project.adminName) }) {
            projects.insert(Project(name: Project.adminName), at: 0)
        }
        return ProjectList(projects: projects, unparsedLines: unparsed)
    }

    /// Peels annotations off the end of the line until only the name is left.
    static func project(from line: String) -> Project? {
        guard line.hasPrefix("- ") else { return nil }
        var rest = Substring(line.dropFirst(2))
        var repos: [String] = []
        var aliases: [String] = []
        var isArchived = false
        while true {
            if let match = rest.firstMatch(of: listAnnotation) {
                let values = match.2.split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if match.1 == "repos" { repos = values + repos } else { aliases = values + aliases }
                rest = rest[..<match.range.lowerBound]
            } else if let match = rest.firstMatch(of: archivedAnnotation) {
                isArchived = true
                rest = rest[..<match.range.lowerBound]
            } else {
                break
            }
        }
        let name = rest.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !name.contains("["), !name.contains("]") else { return nil }
        // Admin cannot be archived, whatever the file says.
        if name.caseInsensitiveCompare(Project.adminName) == .orderedSame { isArchived = false }
        return Project(name: name, repos: repos, aliases: aliases, isArchived: isArchived)
    }
}
