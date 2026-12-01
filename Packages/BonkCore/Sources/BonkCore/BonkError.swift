import Foundation

/// Errors the facade reports for things the user asked for that can't be done.
public enum BonkError: Error, Equatable, Sendable {
    /// The named Project isn't in `projects.md` (by name or Alias) and isn't Admin.
    case unknownProject(String)
    /// A Thought needs some text.
    case emptyThought
}

extension BonkError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unknownProject(let name):
            "Unknown Project \"\(name)\". Add it to projects.md first."
        case .emptyThought:
            "A Thought needs some text."
        }
    }
}
