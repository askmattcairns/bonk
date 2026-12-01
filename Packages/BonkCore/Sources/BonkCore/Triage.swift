import Foundation

extension Thought {
    /// The date on the Thought's line: when it was captured if Kept, otherwise
    /// when it was triaged.
    public var day: Day {
        switch state {
        case .kept(let day), .done(let day), .dropped(let day): day
        }
    }
}

extension DataFolder {
    /// The Thoughts for `day`'s Review, in file order: those captured that day and
    /// still Kept, plus those triaged Done or Dropped that day.
    func reviewThoughts(of day: Day) throws -> [Thought] {
        try inbox().thoughts.filter { $0.day == day }
    }
}

/// A triage outcome for a Thought.
public enum Triage: Hashable, Sendable, CaseIterable {
    /// Stays in the Inbox.
    case kept
    /// Dealt with.
    case done
    /// Not worth doing.
    case dropped
}

extension DataFolder {
    /// Marks `thought` Kept, Done or Dropped, rewriting only its line in `inbox.md`.
    ///
    /// `inbox.md` is re-read first, and the first line that still reads as
    /// `thought` is the one replaced; every other line is left exactly as it was.
    /// Done and Dropped are dated today. Kept again keeps the line's date, since
    /// a triaged line no longer records when it was captured.
    ///
    /// - Returns: the Thought as now written.
    /// - Throws: `BonkError.thoughtNotFound` if no line reads as `thought` any more
    ///   (edited or triaged elsewhere since it was read).
    @discardableResult
    public func triage(_ thought: Thought, as outcome: Triage) throws -> Thought {
        let file = LineFile(url: url.appendingPathComponent(InboxFile.name))
        guard let index = try file.lines().firstIndex(where: { InboxFile.thought(from: $0) == thought }) else {
            throw BonkError.thoughtNotFound(thought.text)
        }
        let today = Day(clock(), in: calendar)
        let state: Thought.State = switch outcome {
        case .kept: thought.isKept ? thought.state : .kept(captured: thought.day)
        case .done: .done(on: today)
        case .dropped: .dropped(on: today)
        }
        let triaged = Thought(text: thought.text, project: thought.project, state: state)
        if triaged != thought { try file.replace(at: index, with: triaged.line) }
        return triaged
    }
}
