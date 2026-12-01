import AppKit
import BonkCore
import SwiftUI

/// The Review of one day, re-read whenever the data folder changes (an Entry from
/// the CLI, "Edit day" in an editor, adding a Project).
@MainActor
@Observable
final class ReviewModel {
    private(set) var day: Day
    private(set) var review: Review?
    private(set) var error: String?

    @ObservationIgnored private let folder: () -> DataFolder
    @ObservationIgnored private var watcher: FolderWatcher?

    init(folder: @escaping () -> DataFolder, day: Day) {
        self.folder = folder
        self.day = day
    }

    func show(_ day: Day) {
        self.day = day
        watcher?.stop()
        watcher = FolderWatcher(url: folder().url) { [weak self] in self?.refresh() }
        refresh()
    }

    func stop() {
        watcher?.stop()
        watcher = nil
    }

    func refresh() {
        do {
            review = try folder().review(of: day)
            error = nil
        } catch {
            review = nil
            self.error = error.localizedDescription
        }
    }

    /// The day as a date, for the date picker.
    var date: Date {
        get {
            let calendar = folder().calendar
            return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? Date()
        }
        set { show(Day(newValue, in: folder().calendar)) }
    }

    func step(by days: Int) {
        let calendar = folder().calendar
        if let next = calendar.date(byAdding: .day, value: days, to: date) { show(Day(next, in: calendar)) }
    }

    var isToday: Bool { day == Day(Date(), in: folder().calendar) }

    /// "Edit day": opens the day file in the default markdown editor.
    func editDay() {
        do {
            NSWorkspace.shared.open(try folder().dayFile(day))
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    func addProject(_ name: String) {
        do {
            try folder().addProject(name)
        } catch {
            NSAlert(error: error).runModal()
        }
        refresh()
    }

    /// Marks one of the day's Thoughts Kept, Done or Dropped in `inbox.md`.
    func triage(_ thought: Thought, as outcome: Triage) {
        do {
            try folder().triage(thought, as: outcome)
        } catch {
            NSAlert(error: error).runModal()
        }
        refresh()
    }
}

/// Opens the Review window, for any day.
@MainActor
final class ReviewWindowController: NSObject, NSWindowDelegate {
    private let model: ReviewModel
    private var window: NSWindow?

    init(folder: @escaping () -> DataFolder) {
        model = ReviewModel(folder: folder, day: Day(Date(), in: folder().calendar))
    }

    func show(_ day: Day) {
        model.show(day)
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: ReviewView(model: model)))
            window.title = "Bonk Review"
            window.styleMask = [.titled, .closable, .resizable]
            window.setContentSize(NSSize(width: 520, height: 560))
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    nonisolated func windowWillClose(_ notification: Notification) {
        MainActor.assumeIsolated { model.stop() }
    }
}

/// "Review Past Day" in the menu: recent days with a Log. The Review window's
/// date picker reaches any other day.
struct ReviewDaysMenu: View {
    let days: [Day]
    let review: (Day) -> Void

    var body: some View {
        Menu("Review Past Day") {
            ForEach(days, id: \.self) { day in
                Button(Self.title(day)) { review(day) }
            }
            if !days.isEmpty { Divider() }
            Button("Other Day…") { review(days.first ?? Day(Date(), in: .current)) }
        }
    }

    static func title(_ day: Day) -> String {
        let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
        return date?.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) ?? day.description
    }
}

/// The Review: a header for choosing the day, then one section after another.
/// Later sections (Hints, triage of the day's Thoughts) slot into `sections`.
struct ReviewView: View {
    @Bindable var model: ReviewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let error = model.error {
                        Text(error).foregroundStyle(.red)
                    } else if let review = model.review {
                        sections(review)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 420, minHeight: 360)
    }

    private var header: some View {
        HStack {
            Button { model.step(by: -1) } label: { Image(systemName: "chevron.left") }
                .help("Previous day")
            DatePicker("Day", selection: $model.date, displayedComponents: .date)
                .labelsHidden()
                .fixedSize()
            Button { model.step(by: 1) } label: { Image(systemName: "chevron.right") }
                .help("Next day")
                .disabled(model.isToday)
            if let review = model.review {
                Text(review.isClosed ? "Day closed" : "Day open")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Edit day") { model.editDay() }
        }
    }

    @ViewBuilder
    private func sections(_ review: Review) -> some View {
        ReviewTotals(review: review)
        ReviewLog(review: review)
        ReviewHints(hints: review.hints)
        ReviewThoughts(thoughts: review.thoughts, triage: model.triage)
        if !review.unknownProjects.isEmpty {
            ReviewSection(title: "Unknown Projects") {
                ForEach(review.unknownProjects, id: \.self) { name in
                    HStack {
                        Text(name)
                        Spacer()
                        Button("Add as a Project") { model.addProject(name) }
                    }
                }
            }
        }
        if !review.unparsedLines.isEmpty {
            ReviewSection(title: "Lines Bonk couldn't read (left as is)") {
                ForEach(review.unparsedLines, id: \.number) { line in
                    Text("\(line.number): \(line.text)").font(.caption.monospaced())
                }
            }
        }
    }
}

/// A titled section of the Review.
struct ReviewSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content
        }
    }
}

/// Tracked, Away and Gap totals.
private struct ReviewTotals: View {
    let review: Review

    var body: some View {
        HStack(spacing: 24) {
            total("Tracked", review.trackedMinutes)
            total("Away", review.awayMinutes)
            total("Gap", review.gapMinutes)
        }
    }

    private func total(_ title: String, _ minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            // Rounded to the nearest 15 minutes, like time per Project.
            Text(ProjectTime(project: title, minutes: minutes).rounded).font(.title2.monospacedDigit())
        }
    }
}

/// The day's Hints: my commits in linked repos, by Project. Read only.
private struct ReviewHints: View {
    let hints: [ProjectHints]

    var body: some View {
        ReviewSection(title: "Hints") {
            if hints.isEmpty {
                Text("No commits in linked repos this day.").foregroundStyle(.secondary)
            }
            ForEach(hints, id: \.project) { group in
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.project).font(.body.weight(.semibold))
                    ForEach(group.commits, id: \.hash) { commit in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(commit.date.formatted(date: .omitted, time: .shortened))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Text(commit.subject)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

/// The Log grouped by Project, with rough time per Project.
private struct ReviewLog: View {
    let review: Review

    var body: some View {
        ReviewSection(title: "Log") {
            if review.projects.isEmpty {
                Text("No Entries this day.").foregroundStyle(.secondary)
            }
            ForEach(review.projects, id: \.project) { group in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(group.project).font(.body.weight(.semibold))
                        Spacer()
                        Text(group.time.rounded).monospacedDigit()
                    }
                    ForEach(Array(group.entries.enumerated()), id: \.offset) { _, entry in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(entry.time.description).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Text(entry.text.isEmpty ? "—" : entry.text)
                            if entry.closesDay {
                                Text("end").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

/// Triage of the day's Thoughts: each one Kept, Done or Dropped.
private struct ReviewThoughts: View {
    let thoughts: [Thought]
    let triage: (Thought, Triage) -> Void

    var body: some View {
        ReviewSection(title: "Thoughts") {
            if thoughts.isEmpty {
                Text("No Thoughts captured this day.").foregroundStyle(.secondary)
            }
            ForEach(Array(thoughts.enumerated()), id: \.offset) { _, thought in
                HStack {
                    Text(thought.text)
                        .strikethrough(!thought.isKept)
                        .foregroundStyle(thought.isKept ? .primary : .secondary)
                    if let project = thought.project {
                        Text(project).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Triage", selection: Binding(
                        get: { Self.outcome(of: thought) },
                        set: { triage(thought, $0) }
                    )) {
                        Text("Kept").tag(Triage.kept)
                        Text("Done").tag(Triage.done)
                        Text("Dropped").tag(Triage.dropped)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }

    private static func outcome(of thought: Thought) -> Triage {
        switch thought.state {
        case .kept: .kept
        case .done: .done
        case .dropped: .dropped
        }
    }
}
