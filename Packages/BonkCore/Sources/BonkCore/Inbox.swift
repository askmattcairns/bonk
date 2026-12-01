import Foundation

/// Something to deal with later, with an optional Project. It is Kept in the
/// Inbox until triaged Done or Dropped.
/// Written `- [ ] text [Project] (YYYY-MM-DD)`; `[Project]` is optional.
public struct Thought: Hashable, Sendable, CustomStringConvertible {
    public let text: String
    public let project: String?
    public let state: State

    public enum State: Hashable, Sendable {
        /// Still in the Inbox; the date it was captured.
        case kept(captured: Day)
        /// Triaged as done on that date.
        case done(on: Day)
        /// Triaged as not worth doing on that date.
        case dropped(on: Day)
    }

    public init(text: String, project: String? = nil, state: State) {
        self.text = text
        self.project = project
        self.state = state
    }

    public var isKept: Bool {
        if case .kept = state { true } else { false }
    }

    /// The date on the Thought's line: when it was captured if Kept, otherwise
    /// when it was triaged.
    public var day: Day {
        switch state {
        case .kept(let day), .done(let day), .dropped(let day): day
        }
    }

    /// `text [Project] (date)`, the line without its checkbox.
    public var description: String {
        var line = text
        if let project { line += " [\(project)]" }
        switch state {
        case .kept(let day): line += " (\(day))"
        case .done(let day): line += " (done \(day))"
        case .dropped(let day): line += " (dropped \(day))"
        }
        return line
    }

    /// The Thought's line in `inbox.md`.
    var line: String {
        let box = switch state {
        case .kept: " "
        case .done: "x"
        case .dropped: "-"
        }
        return "- [\(box)] \(description)"
    }
}

extension DataFolder {
    /// Adds a Kept Thought, captured today, to the end of `inbox.md`.
    ///
    /// - Parameter project: optional; a Project name or Alias from `projects.md`,
    ///   or Admin, matched case-insensitively. The Thought records the listed name.
    /// - Throws: `BonkError.emptyThought` if `text` is blank;
    ///   `BonkError.unknownProject` if no Project answers to `project`;
    ///   `BonkError.archivedProject` if it is archived.
    @discardableResult
    public func addThought(_ text: String, project: String? = nil) throws -> Thought {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw BonkError.emptyThought }
        let name = try project.map { try projectForNewRecord(named: $0).name }
        let thought = Thought(text: text, project: name, state: .kept(captured: Day(clock(), in: calendar)))
        try file(InboxFile.name).append(thought.line)
        return thought
    }
}

/// All Thoughts as read from `inbox.md`, in file order.
public struct Inbox: Sendable {
    public let thoughts: [Thought]
    public let unparsedLines: [UnparsedLine]

    /// The Thoughts still waiting in the Inbox.
    public var kept: [Thought] { thoughts.filter(\.isKept) }
}

extension DataFolder {
    /// The Inbox, read fresh from `inbox.md`; empty if the file doesn't exist.
    public func inbox() throws -> Inbox {
        InboxFile.parse(try file(InboxFile.name).lines())
    }
}

/// Reading the `inbox.md` format.
enum InboxFile {
    static let name = "inbox.md"
    nonisolated(unsafe) private static let thoughtLine =
        /^- \[([ x-])\] (.+?)(?: \[([^\[\]]+)\])? \((?:(done|dropped) )?(\d{4}-\d\d-\d\d)\)$/

    static func parse(_ lines: [String]) -> Inbox {
        let parsed = parseLines(lines, thought(from:))
        return Inbox(thoughts: parsed.records, unparsedLines: parsed.unparsed)
    }

    static func thought(from line: String) -> Thought? {
        guard let match = line.wholeMatch(of: thoughtLine), let day = Day(String(match.5)) else { return nil }
        let state: Thought.State
        switch (match.1, match.4) {
        case (" ", nil): state = .kept(captured: day)
        case ("x", "done"): state = .done(on: day)
        case ("-", "dropped"): state = .dropped(on: day)
        default: return nil
        }
        return Thought(text: String(match.2), project: match.3.map(String.init), state: state)
    }
}
