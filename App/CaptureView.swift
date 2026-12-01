import BonkCore
import SwiftUI

/// The state of one capture: the line being typed and the Project it goes to.
@MainActor
@Observable
final class CaptureModel {
    var text = ""
    var project: String
    /// Typed into the picker to filter the Project list; Tab switches to it.
    var query = "" { didSet { highlighted = 0 } }
    var highlighted = 0
    var isPicking = false
    var error: String?

    private let folder: DataFolder
    private let projectList: ProjectList?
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

    func moveHighlight(by step: Int) {
        let count = matches.count
        guard count > 0 else { return }
        highlighted = (highlighted + step + count) % count
    }

    /// Takes the highlighted match as the Project and goes back to the text.
    func choose() {
        let matches = matches
        if matches.indices.contains(highlighted) { project = matches[highlighted].name }
        query = ""
        isPicking = false
    }

    /// Return in the text field: records the Entry (blank text is fine) and closes.
    func record() {
        do {
            try folder.addEntry(text.trimmingCharacters(in: .whitespacesAndNewlines), project: project)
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
                TextField("What are you working on?", text: $model.text)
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
                     ? "Type to filter · ↑↓ to move · Return to choose · Esc to cancel"
                     : "Return to record · Tab to change Project · Esc to cancel")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { DispatchQueue.main.async { focus = .text } }
        .onChange(of: focus) { _, field in
            if field == .picker {
                model.isPicking = true
            } else if model.isPicking {
                model.choose()
            }
        }
    }

    private var projectField: some View {
        TextField(model.project, text: $model.query)
            .textFieldStyle(.roundedBorder)
            .frame(width: 150)
            .focused($focus, equals: .picker)
            .onSubmit {
                model.choose()
                focus = .text
            }
    }

    private var pickerList: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(model.matches.prefix(8).enumerated()), id: \.element.name) { index, project in
                Text(project.name)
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
            if model.matches.isEmpty {
                Text("No Project matches “\(model.query)”").foregroundStyle(.secondary).padding(.horizontal, 8)
            }
        }
    }
}
