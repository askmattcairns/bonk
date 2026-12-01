import Foundation

/// One markdown file in the data folder, read and written a line at a time.
///
/// Every write re-reads the file from disk first, changes a single line, and
/// writes the whole file back atomically, so edits made in an editor, by the CLI
/// or by the app between two writes survive. Lines are never reformatted.
struct LineFile {
    let url: URL

    /// The file's lines, without line terminators; empty if the file doesn't exist.
    func lines() throws -> [String] {
        let text = try contents()
        guard !text.isEmpty else { return [] }
        var lines = text.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    /// Appends `line` as a new last line.
    func append(_ line: String) throws {
        try update { $0.append(line) }
    }

    /// Re-reads the file, lets `change` edit its lines, and writes the result back
    /// atomically in one go, ending with a newline. For a change that must land
    /// as one write (an Entry together with the Away it logs).
    func update(_ change: (inout [String]) throws -> Void) throws {
        var lines = try lines()
        try change(&lines)
        try write(lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n")
    }

    /// Replaces the line at `index` (0-based, as in `lines()`) with `line`,
    /// leaving every other line and the file's final newline as they were.
    func replace(at index: Int, with line: String) throws {
        var lines = try contents().components(separatedBy: "\n")
        precondition(lines.indices.contains(index), "no line \(index) in \(url.lastPathComponent)")
        lines[index] = line
        try write(lines.joined(separator: "\n"))
    }

    /// Creates the file empty if it doesn't exist; never touches an existing one.
    func create() throws {
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try write("")
    }

    private func contents() throws -> String {
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch CocoaError.fileReadNoSuchFile {
            return ""
        }
    }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url, options: .atomic)
    }
}
