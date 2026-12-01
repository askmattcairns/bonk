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

    private let folder: DataFolder
    private var projectList: ProjectList?
    private let dismiss: () -> Void

    init(folder: DataFolder, dismiss: @escaping () -> Void) {
        self.folder = folder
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
        self.error = error
    }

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
            case .entry: try folder.addEntry(text, project: project)
            case .thought: try folder.addThought(text, project: thoughtProject)
            }
            dismiss()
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
                     ? "Return to record · Tab for a Thought · ⇧Tab to change Project · Esc to cancel"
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
