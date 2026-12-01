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
        var name: String?
        if let project {
            guard let resolved = try projects().project(named: project) else {
                throw BonkError.unknownProject(project)
            }
            guard !resolved.isArchived else { throw BonkError.archivedProject(resolved.name) }
            name = resolved.name
        }
        let thought = Thought(text: text, project: name, state: .kept(captured: Day(clock(), in: calendar)))
        try LineFile(url: url.appendingPathComponent(InboxFile.name)).append(thought.line)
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
        InboxFile.parse(try LineFile(url: url.appendingPathComponent(InboxFile.name)).lines())
    }
}

/// Reading the `inbox.md` format.
enum InboxFile {
    static let name = "inbox.md"
    nonisolated(unsafe) private static let thoughtLine =
        /^- \[([ x-])\] (.+?)(?: \[([^\[\]]+)\])? \((?:(done|dropped) )?(\d{4})-(\d\d)-(\d\d)\)$/

    static func parse(_ lines: [String]) -> Inbox {
        var thoughts: [Thought] = []
        var unparsed: [UnparsedLine] = []
        for (index, line) in lines.enumerated() {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if let thought = thought(from: line) {
                thoughts.append(thought)
            } else {
                unparsed.append(UnparsedLine(number: index + 1, text: line))
            }
        }
        return Inbox(thoughts: thoughts, unparsedLines: unparsed)
    }

    private static func thought(from line: String) -> Thought? {
        guard let match = line.wholeMatch(of: thoughtLine),
              let year = Int(match.5), let month = Int(match.6), let dayOfMonth = Int(match.7),
              (1...12).contains(month), (1...31).contains(dayOfMonth) else { return nil }
        let day = Day(year: year, month: month, day: dayOfMonth)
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
