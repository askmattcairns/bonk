import BonkCore
import SwiftUI

/// The Project suggestions shown in the capture panel: repos under the scan root
/// I committed to today that no Project links. Scanning runs `git` in every repo
/// under the scan root, so it happens off the main thread after the panel opens.
@MainActor
@Observable
final class ProjectSuggestionsModel {
    private(set) var suggestions: [ProjectSuggestion] = []
    /// The Projects a suggestion can be linked to.
    private(set) var projects: [String] = []
    /// Lines in `dismissed-repos.md` that don't parse; they are kept untouched.
    private(set) var unparsedLines: [UnparsedLine] = []
    var error: String?

    @ObservationIgnored private let folder: DataFolder
    /// Called after a suggestion added a Project or linked a repo, so the picker can re-read `projects.md`.
    @ObservationIgnored private let projectsChanged: () -> Void

    init(folder: DataFolder, projectsChanged: @escaping () -> Void = {}) {
        self.folder = folder
        self.projectsChanged = projectsChanged
        Task { await load() }
    }

    private func load() async {
        let folder = folder
        let found = await Task.detached(priority: .utility) {
            (try? folder.projectSuggestions()) ?? []
        }.value
        projects = ((try? folder.activeProjects()) ?? []).map(\.name)
        unparsedLines = (try? folder.dismissedRepos().unparsedLines) ?? []
        suggestions = found
    }

    /// "Add as Project": a new Project named after the repo folder, linked to it.
    func add(_ suggestion: ProjectSuggestion) {
        act(on: suggestion) {
            try folder.addProject(suggestion.name, repos: [suggestion.repo])
            projectsChanged()
        }
    }

    /// "Link to…": links the repo to an existing Project.
    func link(_ suggestion: ProjectSuggestion, to project: String) {
        act(on: suggestion) {
            try folder.linkRepo(suggestion.repo, to: project)
            projectsChanged()
        }
    }

    /// "Dismiss": never suggest this repo again.
    func dismiss(_ suggestion: ProjectSuggestion) {
        act(on: suggestion) { try folder.dismissSuggestion(repo: suggestion.repo) }
    }

    private func act(on suggestion: ProjectSuggestion, _ action: () throws -> Void) {
        do {
            try action()
            suggestions.removeAll { $0 == suggestion }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// One row per suggestion: "new-thing: 2 commits today, not in any Project",
/// with Add as Project, Link to… and Dismiss. Lines of `dismissed-repos.md` that
/// don't parse are reported below them. Absent when there is neither.
struct ProjectSuggestionsList: View {
    let model: ProjectSuggestionsModel

    var body: some View {
        if !model.suggestions.isEmpty || !model.unparsedLines.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(model.suggestions, id: \.repo) { suggestion in
                    row(suggestion)
                }
                ForEach(model.unparsedLines, id: \.number) { line in
                    Text("dismissed-repos.md:\(line.number): couldn't read line, left as is: \(line.text)")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if let error = model.error {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
            .padding(8)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        }
    }

    private func row(_ suggestion: ProjectSuggestion) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Add \(suggestion.name) as a Project, or link it to one?")
                    .font(.caption.weight(.semibold))
                Text("\(suggestion.commitCount) commit\(suggestion.commitCount == 1 ? "" : "s") today in \(suggestion.repo)")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Button("Add as Project") { model.add(suggestion) }
            Menu("Link to…") {
                ForEach(model.projects, id: \.self) { project in
                    Button(project) { model.link(suggestion, to: project) }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            Button("Dismiss") { model.dismiss(suggestion) }
        }
        .controlSize(.small)
    }
}
