import Foundation

/// Changing the Project list. Every change re-reads `projects.md` and appends or
/// replaces a single line; other lines, including ones that don't parse, are kept.
extension DataFolder {
    /// The Projects the capture panel's picker offers: every Project that isn't
    /// archived, in `projects.md` order, with Admin first.
    public func activeProjects() throws -> [Project] {
        let active = try projects().projects.filter { !$0.isArchived }
        let isAdmin = { (project: Project) in project.answers(to: Project.adminName) }
        return active.filter(isAdmin) + active.filter { !isAdmin($0) }
    }

    /// The Project names in `log` that no Project or Alias answers to (archived
    /// Projects count as known), in order of first use, each once ignoring case.
    /// Their Entries are shown as written; the app offers to add these with `addProject`.
    public func unknownProjects(in log: DayLog) throws -> [String] {
        let list = try projects()
        var unknown: [String] = []
        for name in log.entries.map(\.project) where list.project(named: name) == nil {
            if !unknown.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                unknown.append(name)
            }
        }
        return unknown
    }

    /// Adds a Project to the end of `projects.md` (the picker's "New Project…",
    /// or adding an unknown name found in a day file).
    ///
    /// - Throws: `BonkError.invalidProjectName` if `name` can't be written as a
    ///   Project; `BonkError.projectExists` if a Project or Alias already has it,
    ///   archived Projects included.
    @discardableResult
    public func addProject(_ name: String) throws -> Project {
        let project = Project(name: try ProjectsFile.validName(name))
        if try projects().project(named: project.name) != nil {
            throw BonkError.projectExists(name)
        }
        try file(ProjectsFile.name).append(ProjectsFile.line(for: project))
        return project
    }

    /// Links a git repo path to a Project, so its commits become Hints for it.
    /// Linking a repo the Project already has changes nothing.
    ///
    /// - Parameter project: a Project name or Alias, matched case-insensitively.
    /// - Throws: `BonkError.unknownProject`, `BonkError.invalidRepoPath`, or
    ///   `BonkError.repoAlreadyLinked` if another Project has the repo.
    @discardableResult
    public func linkRepo(_ path: String, to project: String) throws -> Project {
        let repo = path.trimmingCharacters(in: .whitespaces)
        guard !repo.isEmpty, !repo.contains(where: { ",()".contains($0) || $0.isNewline }) else {
            throw BonkError.invalidRepoPath(path)
        }
        let list = try projects()
        if let owner = list.projects.first(where: { $0.repos.contains(repo) }),
           !owner.answers(to: project) {
            throw BonkError.repoAlreadyLinked(repo, project: owner.name)
        }
        return try changeProject(named: project) { current in
            current.repos.contains(repo) ? current : current.with(repos: current.repos + [repo])
        }
    }

    /// Archives a Project: it leaves the picker and takes no new Entries, but its
    /// name and Aliases still resolve in old day files. Archiving twice changes nothing.
    ///
    /// - Throws: `BonkError.cannotArchiveAdmin`, `BonkError.unknownProject`.
    @discardableResult
    public func archiveProject(_ name: String) throws -> Project {
        try changeProject(named: name) { current in
            if current.answers(to: Project.adminName) { throw BonkError.cannotArchiveAdmin }
            return current.with(isArchived: true)
        }
    }

    /// Renames a Project the only safe way: `newName` becomes its name and the old
    /// name becomes an Alias, so day files that use the old name still resolve.
    ///
    /// - Throws: `BonkError.cannotRenameAdmin`, `BonkError.unknownProject`,
    ///   `BonkError.invalidProjectName`, `BonkError.projectExists`.
    @discardableResult
    public func renameProject(_ name: String, to newName: String) throws -> Project {
        let valid = try ProjectsFile.validName(newName)
        return try changeProject(named: name) { current in
            if current.answers(to: Project.adminName) { throw BonkError.cannotRenameAdmin }
            try requireUnused(valid, asGiven: newName)
            return current.with(name: valid, aliases: current.aliases + [current.name])
        }
    }

    /// Adds an Alias: another name the Project answers to everywhere (Log, time
    /// per Project, CLI `-p`). Entries keep being written with the Project's name.
    ///
    /// - Throws: `BonkError.unknownProject`, `BonkError.invalidProjectName`,
    ///   `BonkError.projectExists`.
    @discardableResult
    public func addAlias(_ alias: String, to project: String) throws -> Project {
        let valid = try ProjectsFile.validName(alias)
        return try changeProject(named: project) { current in
            try requireUnused(valid, asGiven: alias)
            return current.with(aliases: current.aliases + [valid])
        }
    }

    private func requireUnused(_ name: String, asGiven given: String) throws {
        if try projects().project(named: name) != nil { throw BonkError.projectExists(given) }
    }

    /// Rewrites the line of the Project that answers to `name`, if `change` alters it.
    /// Admin, which needn't be listed, gets a line appended the first time it changes.
    private func changeProject(named name: String, _ change: (Project) throws -> Project) throws -> Project {
        let projectsFile = file(ProjectsFile.name)
        let lines = try projectsFile.lines()
        guard let current = ProjectsFile.parse(lines).project(named: name) else {
            throw BonkError.unknownProject(name)
        }
        let changed = try change(current)
        guard changed != current else { return current }
        let index = lines.firstIndex { ProjectsFile.project(from: $0)?.name == current.name }
        if let index {
            try projectsFile.replace(at: index, with: ProjectsFile.line(for: changed))
        } else {
            try projectsFile.append(ProjectsFile.line(for: changed))
        }
        return changed
    }
}

extension Project {
    func with(
        name: String? = nil, repos: [String]? = nil, aliases: [String]? = nil, isArchived: Bool? = nil
    ) -> Project {
        Project(
            name: name ?? self.name,
            repos: repos ?? self.repos,
            aliases: aliases ?? self.aliases,
            isArchived: isArchived ?? self.isArchived)
    }
}

extension ProjectsFile {
    /// The `projects.md` line for `project`: `- Name (repos: …) (aliases: …) (archived)`.
    static func line(for project: Project) -> String {
        var line = "- \(project.name)"
        if !project.repos.isEmpty { line += " (repos: \(project.repos.joined(separator: ", ")))" }
        if !project.aliases.isEmpty { line += " (aliases: \(project.aliases.joined(separator: ", ")))" }
        if project.isArchived { line += " (archived)" }
        return line
    }

    /// `name` trimmed, if it reads back from `projects.md` as exactly that name.
    /// Commas are refused too, since a renamed Project's old name joins its Alias list.
    static func validName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.contains(where: { $0.isNewline || $0 == "," }),
              project(from: "- \(trimmed)") == Project(name: trimmed) else {
            throw BonkError.invalidProjectName(name)
        }
        return trimmed
    }
}
