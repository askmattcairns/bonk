import BonkCore
import Foundation

let usage = """
    usage: bonk "text" [-p Project]   add an Entry now (Project defaults to the last used)
           bonk today                 print today's Log
           bonk --version

    """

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
let folder = DataFolder(url: DataFolder.location())

do {
    switch arguments.first {
    case nil, "-h", "--help":
        fail(usage, code: arguments.isEmpty ? 64 : 0)
    case "--version", "-v":
        print("bonk \(DataFolder.version)")
    case "today" where arguments.count == 1:
        let log = try folder.today()
        warn(log.unparsedLines, in: log.fileName)
        for entry in log.entries {
            print(entry)
        }
        let times = try folder.timeByProject()
        if !times.isEmpty {
            print("")
            let width = times.map(\.project.count).max()!
            for time in times {
                print("\(time.project.padding(toLength: width, withPad: " ", startingAt: 0))  \(time.rounded)")
            }
        }
    default:
        var words: [String] = []
        var project: String?
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            if argument == "-p" || argument == "--project" {
                guard let name = rest.popFirst() else { fail("bonk: \(argument) needs a Project name", code: 64) }
                project = name
            } else {
                words.append(argument)
            }
        }
        let projects = try folder.projects()
        warn(projects.unparsedLines, in: "projects.md")
        let entry = try folder.addEntry(words.joined(separator: " "), project: project)
        print(entry)
    }
} catch {
    fail("bonk: \(error.localizedDescription)")
}
