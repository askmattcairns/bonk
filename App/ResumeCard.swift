import AppKit
import BonkCore
import SwiftUI

/// The Resume in the Bonk panel: "where was I" after a night or a long break.
/// The last Entry, the last Entry and Kept Thoughts of each recently active
/// Project, and "Copy standup" for the previous working day.
struct ResumeCard: View {
    let resume: Resume
    /// Builds the Standup when it's copied, so it's read fresh.
    let standup: () throws -> Standup

    @State private var copied: Day?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Where you were").font(.headline)
                Spacer()
                Button(copied.map { "Copied \($0)" } ?? "Copy standup", action: copyStandup)
                    .controlSize(.small)
                    .help("Copies a markdown summary of the previous working day's Log")
            }
            if let last = resume.lastEntry {
                Text("Last: \(Self.describe(last, project: true))").font(.callout)
            } else {
                Text("No Entries yet.").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(resume.projects, id: \.project) { project in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(project.project): ").bold() + Text(Self.describe(project.lastEntry, project: false))
                    ForEach(Array(project.thoughts.enumerated()), id: \.offset) { _, thought in
                        Label(thought.text, systemImage: "lightbulb")
                            .foregroundStyle(.secondary)
                            .padding(.leading, 10)
                    }
                }
                .font(.caption)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }

    private func copyStandup() {
        do {
            let standup = try standup()
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(standup.text, forType: .string)
            copied = standup.day
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// `[Project] text (2026-11-30 17:30)`; blank text reads "still on it".
    private static func describe(_ resumeEntry: ResumeEntry, project: Bool) -> String {
        let entry = resumeEntry.entry
        var text = entry.text.isEmpty ? "still on it" : entry.text
        if project { text = "[\(entry.project)] \(text)" }
        return "\(text) (\(resumeEntry.day) \(entry.time))"
    }
}
