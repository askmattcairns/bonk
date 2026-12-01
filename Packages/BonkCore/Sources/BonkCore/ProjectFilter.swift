import Foundation

extension ProjectList {
    /// The Projects the picker shows for `query`, typed to filter.
    ///
    /// Archived Projects are never offered. An empty query keeps every other Project in file order. Otherwise Projects whose
    /// name or an Alias starts with the query come first, then those that merely
    /// contain it; case is ignored and file order is kept within each group.
    public func matching(_ query: String) -> [Project] {
        let projects = projects.filter { !$0.isArchived }
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return projects }
        let names = { (project: Project) in [project.name] + project.aliases }
        let prefixed = projects.filter { names($0).contains { $0.range(of: query, options: [.caseInsensitive, .anchored]) != nil } }
        let containing = projects.filter { project in
            !prefixed.contains(project)
                && names(project).contains { $0.range(of: query, options: .caseInsensitive) != nil }
        }
        return prefixed + containing
    }
}
