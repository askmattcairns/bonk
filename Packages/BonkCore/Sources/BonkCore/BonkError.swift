import Foundation

/// Errors the facade reports for things the user asked for that can't be done.
public enum BonkError: Error, Equatable, Sendable {
    /// The named Project isn't in `projects.md` (by name or Alias) and isn't Admin.
    case unknownProject(String)
    /// A Thought needs some text.
    case emptyThought
    /// A Project or Alias already answers to this name (case-insensitively).
    case projectExists(String)
    /// The name can't be written to `projects.md` as given (empty, brackets,
    /// a trailing annotation, a comma in a list, a line break).
    case invalidProjectName(String)
    /// The repo path is already linked to another Project.
    case repoAlreadyLinked(String, project: String)
    /// The repo path can't be written to `projects.md` (empty, a comma, parentheses).
    case invalidRepoPath(String)
    /// Admin always exists and cannot be archived.
    case cannotArchiveAdmin
    /// Admin always exists under that name and cannot be renamed.
    case cannotRenameAdmin
    /// The Project is archived, so new Entries can't go to it.
    case archivedProject(String)
    /// No line in `inbox.md` reads as this Thought any more.
    case thoughtNotFound(String)
}

extension BonkError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unknownProject(let name):
            "Unknown Project \"\(name)\". Add it to projects.md first."
        case .emptyThought:
            "A Thought needs some text."
        case .projectExists(let name):
            "A Project or Alias called \"\(name)\" already exists."
        case .invalidProjectName(let name):
            "\"\(name)\" can't be used as a Project name."
        case .repoAlreadyLinked(let path, let project):
            "\(path) is already linked to \(project)."
        case .invalidRepoPath(let path):
            "\"\(path)\" can't be used as a repo path."
        case .cannotArchiveAdmin:
            "Admin can't be archived."
        case .cannotRenameAdmin:
            "Admin can't be renamed."
        case .archivedProject(let name):
            "\(name) is archived. Remove (archived) from its line in projects.md to log to it again."
        case .thoughtNotFound(let text):
            "The Thought \"\(text)\" has changed in inbox.md since it was read."
        }
    }
}
