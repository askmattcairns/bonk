import BonkCore
import Foundation

let usage = """
    usage: bonk "text" [-p Project]   add an Entry now (Project defaults to the last used)
           bonk later "text" [-p Project]
                                      add a Thought to the Inbox (Project optional)
           bonk today                 print today's Log
           bonk review [YYYY-MM-DD]   print a day's Review (default today)
           bonk inbox                 list Kept Thoughts
           bonk resume                print where you were: last Entries and Kept Thoughts
           bonk standup               print the previous working day's Standup (markdown)
           bonk --version

    """

/// Splits `arguments` into the text and an optional `-p`/`--project` Project.
func textAndProject(_ arguments: ArraySlice<String>) -> (text: String, project: String?) {
    var words: [String] = []
    var project: String?
    var rest = arguments
    while let argument = rest.popFirst() {
        if argument == "-p" || argument == "--project" {
            guard let name = rest.popFirst() else { fail("bonk: \(argument) needs a Project name", code: 64) }
            project = name
        } else {
            words.append(argument)
        }
    }
    return (words.joined(separator: " "), project)
}

func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data((message.hasSuffix("\n") ? message : message + "\n").utf8))
    exit(code)
}

func warn(_ unparsed: [UnparsedLine], in file: String) {
    for line in unparsed {
        FileHandle.standardError.write(Data("bonk: \(file):\(line.number): couldn't read line, left as is: \(line.text)\n".utf8))
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
// The data folder and Settings saved by the app, unless BONK_DIR is set.
let folder = DataFolder.configured()

do {
    switch arguments.first {
    case nil, "-h", "--help":
        fail(usage, code: arguments.isEmpty ? 64 : 0)
    case "--version", "-v":
        print("bonk \(DataFolder.version)")
    case "today" where arguments.count == 1:
        let log = try folder.today()
        warn(log.unparsedLines, in: log.fileName)
        // Entries and Away periods, logged ones too, in time order (an Away period sorts by its end).
        let lines = log.entries.map { ($0.time, "\($0)") } + (log.away + log.loggedAway).map { ($0.end, "\($0)") }
        for line in lines.enumerated().sorted(by: { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }) {
            print(line.element.1)
        }
        let times = try folder.timeByProject()
        if !times.isEmpty {
            print("")
            let width = times.map(\.project.count).max()!
            for time in times {
                print("\(time.project.padding(toLength: width, withPad: " ", startingAt: 0))  \(time.rounded)")
            }
        }
    case "review" where arguments.count <= 2:
        let day: Day
        if arguments.count == 2 {
            guard let parsed = Day(arguments[1]) else { fail("bonk: not a date (YYYY-MM-DD): \(arguments[1])", code: 64) }
            day = parsed
        } else {
            day = Day(Date(), in: folder.calendar)
        }
        let review = try folder.review(of: day)
        warn(review.unparsedLines, in: "\(day).md")
        print("Review of \(day)\(review.isClosed ? "" : " (day still open)")")
        for group in review.projects {
            print("\n\(group.project)  \(group.time.rounded)")
            for entry in group.entries {
                print("  \(entry.time) \(entry.text)\(entry.closesDay ? " (end)" : "")")
            }
        }
        if review.projects.isEmpty { print("\nNo Entries.") }
        let total = { (minutes: Int) in ProjectTime(project: "", minutes: minutes).rounded }
        print("\nTracked \(total(review.trackedMinutes)) · Away \(total(review.awayMinutes)) · Gap \(total(review.gapMinutes))")
        if !review.thoughts.isEmpty {
            print("\nThoughts")
            for thought in review.thoughts { print("  \(thought)") }
        }
        for name in review.unknownProjects {
            print("Unknown Project: \(name) (add it to projects.md)")
        }
    case "resume" where arguments.count == 1:
        let resume = try folder.resume()
        if let last = resume.lastEntry {
            print("Last: \(last.day) \(last.entry)")
        } else {
            print("No Entries yet.")
        }
        for project in resume.projects {
            print("\n\(project.project): \(project.lastEntry.day) \(project.lastEntry.entry)")
            for thought in project.thoughts { print("  - [ ] \(thought.text)") }
        }
    case "standup" where arguments.count == 1:
        print(try folder.standup().text, terminator: "")
    case "later":
        let (text, project) = textAndProject(arguments.dropFirst())
        if project != nil { warn(try folder.projects().unparsedLines, in: "projects.md") }
        print(try folder.addThought(text, project: project))
    case "inbox" where arguments.count == 1:
        let inbox = try folder.inbox()
        warn(inbox.unparsedLines, in: "inbox.md")
        for thought in inbox.kept {
            print(thought)
        }
    default:
        let (text, project) = textAndProject(arguments[...])
        let projects = try folder.projects()
        warn(projects.unparsedLines, in: "projects.md")
        print(try folder.addEntry(text, project: project))
    }
} catch {
    fail("bonk: \(error.localizedDescription)")
}
