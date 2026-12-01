import AppKit
import BonkCore
import SwiftUI

/// Project names in today's day file that `projects.md` doesn't know. Their
/// Entries are shown as written; the menu offers to add each one as a Project.
@MainActor
@Observable
final class UnknownProjects {
    private(set) var names: [String] = []

    @ObservationIgnored private let folder: () -> DataFolder
    @ObservationIgnored private var watcher: FolderWatcher?

    init(folder: @escaping () -> DataFolder) {
        self.folder = folder
    }

    /// Re-reads whenever a day file or `projects.md` changes.
    func start() {
        watcher?.stop()
        watcher = FolderWatcher(url: folder().url) { [weak self] in self?.refresh() }
        refresh()
    }

    func refresh() {
        let folder = folder()
        names = (try? folder.unknownProjects(in: folder.today())) ?? []
    }

    func add(_ name: String) {
        do {
            try folder().addProject(name)
        } catch {
            NSAlert(error: error).runModal()
        }
        refresh()
    }
}

/// The menu section for `UnknownProjects`; absent when there are none.
struct UnknownProjectsMenu: View {
    let unknown: UnknownProjects

    var body: some View {
        if !unknown.names.isEmpty {
            Divider()
            Text("Unknown Projects in today's Log")
            ForEach(unknown.names, id: \.self) { name in
                Button("Add “\(name)” as a Project") { unknown.add(name) }
            }
        }
    }
}
