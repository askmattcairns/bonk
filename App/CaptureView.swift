import BonkCore
import SwiftUI

/// The state of one capture: the line being typed, whether it is an Entry or
/// a Thought, and the Project it goes to.
@MainActor
@Observable
final class CaptureModel {
    enum Mode { case entry, thought }

    var text = ""
    /// Tab toggles it.
    var mode = Mode.entry {
        didSet {
            query = ""
            isPicking = false
        }
    }
    /// The Entry's Project: required, the last used by default.
    var project: String
    /// The Thought's Project: optional, none by default.
    var thoughtProject: String?
    /// Typed into the picker to filter the Project list; Shift-Tab switches to it.
    var query = "" { didSet { highlighted = 0 } }
    var highlighted = 0
    var isPicking = false
    var error: String?
    /// The Away periods and Gap the Entry looks back over; nil if they couldn't be read.
    let sinceLastEntry: SinceLastEntry?
    /// My commits in linked repos since the last Entry, by Project, to jog the memory.
    let hints: [ProjectHints]
    /// Log the Away since the last Entry as part of this Entry, instead of leaving it Away.
    var logAway = false
    /// The Entry closes the day (`(end)`): on for the Last Bonk and "Close day…".
    var closesDay: Bool
    /// The Resume, shown whenever it's due (the first Entry of the day, or after
    /// a long Away), however the panel was opened; nil otherwise.
    let resume: Resume?
    /// A Bonk opened the panel, so it shows Project suggestions ("in the next Bonk panel").
    let showsSuggestions: Bool

    private let folder: DataFolder
    private var projectList: ProjectList?
    private let dismiss: (_ closedDay: Bool) -> Void

    /// - Parameter dismiss: closes the panel; `closedDay` is true if an Entry just closed the day.
    /// - Parameter bonk: a Bonk opened the panel, so it shows Project suggestions.
    init(folder: DataFolder, closesDay: Bool = false, bonk: Bool = false,
         dismiss: @escaping (_ closedDay: Bool) -> Void) {
        self.folder = folder
        self.closesDay = closesDay
        showsSuggestions = bonk
        self.dismiss = dismiss
        var error: String?
        do {
            projectList = try folder.projects()
        } catch let failure {
            projectList = nil
            error = failure.localizedDescription
        }
        do {
            project = try folder.lastUsedProject()
        } catch let failure {
            project = Project.adminName
            error = error ?? failure.localizedDescription
        }
        sinceLastEntry = try? folder.sinceLastEntry()
        resume = (try? folder.isResumeDue()) ?? false ? try? folder.resume() : nil
        hints = (try? folder.hintsSinceLastEntry()) ?? []
        self.error = error
    }

    /// Repos I committed to today that no Project links, loaded in the background
    /// the first time the panel shows them.
    @ObservationIgnored private(set) lazy var suggestions = ProjectSuggestionsModel(folder: folder) { [weak self] in
        self?.reloadProjects()
    }

    /// Re-reads `projects.md` for the picker, after a Project suggestion changed it.
    func reloadProjects() {
        projectList = (try? folder.projects()) ?? projectList
    }

    /// The Standup, read fresh, for "Copy standup".
    func standup() throws -> Standup { try folder.standup() }

    var matches: [Project] { projectList?.matching(query) ?? [] }

    /// The Project the capture will be recorded with; nil is a Thought with no Project.
    var currentProject: String? { mode == .entry ? project : thoughtProject }

    /// The picker's rows. In Thought mode an unfiltered list starts with "No Project" (nil).
    var options: [String?] {
        let names: [String?] = matches.map(\.name)
        return mode == .thought && query.trimmingCharacters(in: .whitespaces).isEmpty ? [nil] + names : names
    }

    /// The picker offers "New Project…" for the query when it matches nothing.
    var offersNewProject: Bool {
        options.isEmpty && !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// "New Project…": adds the query to `projects.md` and takes it as the Project.
    /// - Returns: false, with `error` set, if it couldn't be added.
    @discardableResult
    func addNewProject() -> Bool {
        do {
            let added = try folder.addProject(query)
            projectList = try folder.projects()
            switch mode {
            case .entry: project = added.name
            case .thought: thoughtProject = added.name
            }
            error = nil
            query = ""
            isPicking = false
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func toggleMode() {
        mode = mode == .entry ? .thought : .entry
        error = nil
    }

    func moveHighlight(by step: Int) {
        let count = options.count
        guard count > 0 else { return }
        highlighted = (highlighted + step + count) % count
    }

    /// Takes the highlighted match as the Project and goes back to the text.
    func choose() {
        let options = options
        if options.indices.contains(highlighted) {
            switch mode {
            case .entry: project = options[highlighted] ?? project
            case .thought: thoughtProject = options[highlighted]
            }
        }
        query = ""
        isPicking = false
    }

    /// Return in the text field: records the Entry (blank text is fine) or the
    /// Thought (text required) and closes.
    func record() {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            switch mode {
            case .entry: try folder.addEntry(text, project: project, logAway: logAway, closesDay: closesDay)
            case .thought: try folder.addThought(text, project: thoughtProject)
            }
            dismiss(mode == .entry && closesDay)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct CaptureView: View {
    @Bindable var model: CaptureModel
    @FocusState private var focus: Field?

    enum Field { case text, picker }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let resume = model.resume {
                ResumeCard(resume: resume, standup: model.standup)
            }
            if model.mode == .entry, let since = model.sinceLastEntry {
                SinceLastEntryHeader(since: since, logAway: $model.logAway)
            }
            if model.mode == .entry, !model.hints.isEmpty {
                HintsList(hints: model.hints)
            }
            if model.mode == .entry, model.showsSuggestions {
                ProjectSuggestionsList(model: model.suggestions)
            }
            if model.mode == .entry {
                Toggle("Close the day with this Entry", isOn: $model.closesDay)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                    .keyboardShortcut("e", modifiers: .command)
                    .help("⌘E")
            }
            HStack(spacing: 10) {
                modeBadge
                TextField(model.mode == .entry ? "What are you working on?" : "What's for later?",
                          text: $model.text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20))
                    .focused($focus, equals: .text)
                    .onSubmit { model.record() }
                projectField
            }
            if model.isPicking {
                pickerList
            }
            if let error = model.error {
                Text(error).font(.callout).foregroundStyle(.red)
            } else {
                Text(model.isPicking
                     ? model.offersNewProject
                     ? "Return to add this Project · Esc to cancel"
                     : "Type to filter · ↑↓ to move · Return to choose · Esc to cancel"
                     : model.mode == .entry
                     ? model.closesDay
                     ? "Return to record and close the day · ⌘E to keep it open · ⇧Tab to change Project · Esc to cancel"
                     : "Return to record · Tab for a Thought · ⇧Tab to change Project · Esc to cancel"
                     : "Return to save for later · Tab for an Entry · ⇧Tab to set a Project · Esc to cancel")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { DispatchQueue.main.async { focus = .text } }
        .onChange(of: model.isPicking) { _, picking in
            if picking && focus != .picker { focus = .picker }
        }
        .onChange(of: model.mode) { _, _ in focus = .text }
        .onChange(of: focus) { _, field in
            if field == .picker {
                model.isPicking = true
            } else if model.isPicking {
                model.choose()
            }
        }
    }

    /// Which mode is active: a coloured label in front of the text field.
    private var modeBadge: some View {
        let isEntry = model.mode == .entry
        return Label(isEntry ? "Entry" : "Thought", systemImage: isEntry ? "clock" : "lightbulb")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(isEntry ? Color.accentColor : Color.orange, in: Capsule())
            .fixedSize()
    }

    private var projectField: some View {
        TextField(model.currentProject ?? "No Project", text: $model.query)
            .textFieldStyle(.roundedBorder)
            .frame(width: 150)
            .focused($focus, equals: .picker)
            .onSubmit {
                if model.offersNewProject {
                    if model.addNewProject() { focus = .text }
                } else {
                    model.choose()
                    focus = .text
                }
            }
    }

    private var pickerList: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(model.options.prefix(8).enumerated()), id: \.offset) { index, project in
                Text(project ?? "No Project")
                    .foregroundStyle(project == nil ? .secondary : .primary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(index == model.highlighted ? Color.accentColor.opacity(0.25) : .clear,
                                in: RoundedRectangle(cornerRadius: 5))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.highlighted = index
                        model.choose()
                        focus = .text
                    }
            }
            if model.offersNewProject {
                Text("New Project “\(model.query.trimmingCharacters(in: .whitespaces))”…")
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.accentColor.opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if model.addNewProject() { focus = .text }
                    }
            } else if model.options.isEmpty {
                Text("No Project matches “\(model.query)”").foregroundStyle(.secondary).padding(.horizontal, 8)
            }
        }
    }
}

/// Above the Entry: "Since 11:00 you were…", the Gap it covers, and any Away
/// since the last Entry with the choice to log it as part of this Entry.
private struct SinceLastEntryHeader: View {
    let since: SinceLastEntry
    @Binding var logAway: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Since \(since.since.description) you were…").font(.callout)
            if since.gapMinutes > 0 {
                Text("Gap: \(Self.duration(since.gapMinutes)), covered by this Entry")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !since.away.isEmpty {
                Toggle(isOn: $logAway) {
                    Text("Log Away \(since.away.map { "\($0.start)–\($0.end)" }.joined(separator: ", "))"
                         + " (\(Self.duration(since.away.map(\.minutes).reduce(0, +)))) as part of this Entry")
                        .font(.caption)
                }
                .toggleStyle(.checkbox)
                .keyboardShortcut("l", modifiers: .command)
                .help("⌘L")
            }
        }
    }

    static func duration(_ minutes: Int) -> String {
        switch (minutes / 60, minutes % 60) {
        case (0, let rest): return "\(rest)m"
        case (let hours, 0): return "\(hours)h"
        case (let hours, let rest): return "\(hours)h \(rest)m"
        }
    }
}

/// Hints beside the Entry: "3 commits to ClientGiant" and their subjects. Read only:
/// a Hint never becomes an Entry.
private struct HintsList: View {
    let hints: [ProjectHints]
    /// Subjects shown per Project; the rest are counted.
    static let shown = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(hints, id: \.project) { group in
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(group.commits.count) commit\(group.commits.count == 1 ? "" : "s") to \(group.project)")
                        .font(.caption.weight(.semibold))
                    ForEach(group.commits.suffix(Self.shown), id: \.hash) { commit in
                        Text("· \(commit.subject)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
    }
}
