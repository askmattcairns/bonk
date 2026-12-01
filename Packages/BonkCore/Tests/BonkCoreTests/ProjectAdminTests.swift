import Foundation
import Testing
import BonkCore

@Suite("Managing Projects")
struct ProjectAdminTests {
    static let projectsFile = ProjectTests.projectsFile

    @Test("the picker offers active Projects only, Admin first")
    func pickerHidesArchived() throws {
        let fixture = Fixture()
        fixture.write("projects.md", Self.projectsFile)
        #expect(try fixture.folder.activeProjects().map(\.name) == ["Admin", "ClientGiant", "Bonk"])
    }

    @Test("the picker's filter never offers an archived Project, even by name or Alias")
    func filterHidesArchived() throws {
        let fixture = Fixture()
        fixture.write("projects.md", Self.projectsFile + "- Older (aliases: Thing2) (archived)\n")
        let list = try fixture.folder.projects()
        #expect(list.matching("").map(\.name) == ["Admin", "ClientGiant", "Bonk"])
        #expect(list.matching("thing").isEmpty)
    }

    @Test("Admin stays in the picker even if projects.md marks it archived")
    func adminNeverArchivedByHand() throws {
        let fixture = Fixture()
        fixture.write("projects.md", "- Admin (archived)\n- Bonk\n")
        #expect(try fixture.folder.activeProjects().map(\.name) == ["Admin", "Bonk"])
    }

    @Test("adding a Project appends it to projects.md, ready to log to")
    func addProject() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", "- Admin\n# keep me\n- Bonk")
        let added = try fixture.folder.addProject("  Side Quest ")
        #expect(added == Project(name: "Side Quest"))
        #expect(fixture.read("projects.md") == "- Admin\n# keep me\n- Bonk\n- Side Quest\n")
        try fixture.folder.addEntry("start", project: "side quest")
        #expect(fixture.read("2026-12-01.md") == "- 10:58 [Side Quest] start\n")
    }

    @Test("adding a Project creates projects.md if there isn't one")
    func addFirstProject() throws {
        let fixture = Fixture()
        try fixture.folder.addProject("Bonk")
        #expect(fixture.read("projects.md") == "- Bonk\n")
        #expect(try fixture.folder.activeProjects().map(\.name) == ["Admin", "Bonk"])
    }

    @Test("won't add a Project whose name is already taken by a Project or an Alias")
    func addProjectClash() throws {
        let fixture = Fixture()
        fixture.write("projects.md", Self.projectsFile)
        for name in ["bonk", "WORKLOG", "admin", "old thing"] {
            #expect(throws: BonkError.projectExists(name)) { try fixture.folder.addProject(name) }
        }
        #expect(fixture.read("projects.md") == Self.projectsFile)
    }

    @Test("won't add a name the projects.md format can't hold")
    func addProjectInvalidName() throws {
        let fixture = Fixture()
        for name in ["", "   ", "a [b]", "Thing (archived)", "Thing (aliases: x)", "two\nlines"] {
            #expect(throws: BonkError.invalidProjectName(name)) { try fixture.folder.addProject(name) }
        }
        #expect(fixture.read("projects.md") == nil)
    }

    @Test("linking a repo rewrites only that Project's line, found by name or Alias")
    func linkRepo() throws {
        let fixture = Fixture()
        fixture.write("projects.md", "- Admin\n## notes\n- Bonk (aliases: Worklog)\n- ClientGiant\n")
        let linked = try fixture.folder.linkRepo(" ~/code/bonk-cli ", to: "worklog")
        #expect(linked == Project(name: "Bonk", repos: ["~/code/bonk-cli"], aliases: ["Worklog"]))
        try fixture.folder.linkRepo("~/code/@matt-cairns/bonk", to: "Bonk")
        try fixture.folder.linkRepo("~/code/bonk-cli", to: "Bonk")
        #expect(fixture.read("projects.md") == """
            - Admin
            ## notes
            - Bonk (repos: ~/code/bonk-cli, ~/code/@matt-cairns/bonk) (aliases: Worklog)
            - ClientGiant

            """)
    }

    @Test("linking a repo to Admin when projects.md doesn't list Admin adds its line")
    func linkRepoToImplicitAdmin() throws {
        let fixture = Fixture()
        fixture.write("projects.md", "- Bonk\n")
        try fixture.folder.linkRepo("~/code/dotfiles", to: "admin")
        #expect(fixture.read("projects.md") == "- Bonk\n- Admin (repos: ~/code/dotfiles)\n")
        #expect(try fixture.folder.activeProjects().map(\.name) == ["Admin", "Bonk"])
    }

    @Test("won't link a repo that another Project already has, or to an unknown Project")
    func linkRepoRefusals() throws {
        let fixture = Fixture()
        fixture.write("projects.md", Self.projectsFile)
        #expect(throws: BonkError.repoAlreadyLinked("~/code/clientgiant-web", project: "ClientGiant")) {
            try fixture.folder.linkRepo("~/code/clientgiant-web", to: "Bonk")
        }
        #expect(throws: BonkError.unknownProject("Nope")) {
            try fixture.folder.linkRepo("~/code/x", to: "Nope")
        }
        for path in ["", "~/a, ~/b", "~/code/(x)"] {
            #expect(throws: BonkError.invalidRepoPath(path)) { try fixture.folder.linkRepo(path, to: "Bonk") }
        }
        #expect(fixture.read("projects.md") == Self.projectsFile)
    }

    @Test("archiving hides a Project from the picker and keeps it resolvable for old Logs")
    func archive() throws {
        let fixture = Fixture()
        fixture.write("projects.md", "- ClientGiant (repos: ~/code/cg)\n- Bonk\n")
        let archived = try fixture.folder.archiveProject("clientgiant")
        #expect(archived == Project(name: "ClientGiant", repos: ["~/code/cg"], isArchived: true))
        try fixture.folder.archiveProject("ClientGiant")
        #expect(fixture.read("projects.md") == "- ClientGiant (repos: ~/code/cg) (archived)\n- Bonk\n")
        #expect(try fixture.folder.activeProjects().map(\.name) == ["Admin", "Bonk"])
        #expect(try fixture.folder.projects().project(named: "ClientGiant")?.isArchived == true)
    }

    @Test("Admin cannot be archived")
    func archiveAdmin() throws {
        let fixture = Fixture()
        fixture.write("projects.md", "- Admin\n")
        #expect(throws: BonkError.cannotArchiveAdmin) { try fixture.folder.archiveProject("admin") }
        #expect(fixture.read("projects.md") == "- Admin\n")
    }

    @Test("new Entries can't go to an archived Project")
    func noLoggingToArchived() throws {
        let fixture = Fixture(now: "2026-12-01 10:58")
        fixture.write("projects.md", Self.projectsFile)
        #expect(throws: BonkError.archivedProject("Old Thing")) {
            try fixture.folder.addEntry("one more", project: "old thing")
        }
        #expect(fixture.read("2026-12-01.md") == nil)
    }

    @Test("the default Project skips an archived last-used Project and names the Project, not an Alias")
    func defaultSkipsArchived() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        fixture.write("projects.md", Self.projectsFile)
        fixture.write("2026-11-27.md", "- 10:00 [worklog] hotkey\n- 11:00 [Old Thing] wrapping up\n")
        #expect(try fixture.folder.lastUsedProject() == "Bonk")
        try fixture.folder.addEntry("monday")
        #expect(fixture.read("2026-12-01.md") == "- 09:05 [Bonk] monday\n")
    }

    @Test("renaming keeps the old name as an Alias, so old day files and -p still resolve")
    func rename() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        fixture.write("projects.md", "- ClientGiant (repos: ~/code/cg) (aliases: CG)\n")
        fixture.write("2026-11-30.md", "- 10:00 [ClientGiant] auth\n")
        let renamed = try fixture.folder.renameProject("clientgiant", to: "Giant Corp")
        #expect(renamed == Project(name: "Giant Corp", repos: ["~/code/cg"], aliases: ["CG", "ClientGiant"]))
        #expect(fixture.read("projects.md") == "- Giant Corp (repos: ~/code/cg) (aliases: CG, ClientGiant)\n")
        #expect(try fixture.folder.lastUsedProject() == "Giant Corp")
        try fixture.folder.addEntry("more auth", project: "ClientGiant")
        #expect(fixture.read("2026-12-01.md") == "- 09:05 [Giant Corp] more auth\n")
    }

    @Test("adding an Alias makes the Project answer to it")
    func addAlias() throws {
        let fixture = Fixture(now: "2026-12-01 09:05")
        fixture.write("projects.md", "- Bonk\n")
        let project = try fixture.folder.addAlias(" BK ", to: "bonk")
        #expect(project == Project(name: "Bonk", aliases: ["BK"]))
        #expect(fixture.read("projects.md") == "- Bonk (aliases: BK)\n")
        try fixture.folder.addEntry("x", project: "bk")
        #expect(fixture.read("2026-12-01.md") == "- 09:05 [Bonk] x\n")
    }

    @Test("won't rename or alias onto a name already in use, rename Admin, or write a bad name")
    func aliasRefusals() throws {
        let fixture = Fixture()
        fixture.write("projects.md", Self.projectsFile)
        #expect(throws: BonkError.projectExists("worklog")) { try fixture.folder.addAlias("worklog", to: "ClientGiant") }
        #expect(throws: BonkError.projectExists("Old Thing")) { try fixture.folder.renameProject("Bonk", to: "Old Thing") }
        #expect(throws: BonkError.cannotRenameAdmin) { try fixture.folder.renameProject("Admin", to: "Ops") }
        #expect(throws: BonkError.invalidProjectName("a, b")) { try fixture.folder.addAlias("a, b", to: "Bonk") }
        #expect(throws: BonkError.invalidProjectName("x [y]")) { try fixture.folder.renameProject("Bonk", to: "x [y]") }
        #expect(throws: BonkError.unknownProject("Nope")) { try fixture.folder.addAlias("N", to: "Nope") }
        #expect(fixture.read("projects.md") == Self.projectsFile)
    }

    @Test("time per Project counts an Alias or other casing as its Project; unknown names stay as written")
    func timeResolvesAliases() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("projects.md", Self.projectsFile)
        fixture.write("2026-12-01.md", """
            - 10:00 [Bonk] a
            - 11:00 [worklog] b
            - 11:30 [Mystery] c
            - 12:00 [BONK] d

            """)
        #expect(try fixture.folder.timeByProject() == [
            ProjectTime(project: "Bonk", minutes: 150),
            ProjectTime(project: "Mystery", minutes: 30),
        ])
    }

    @Test("an unknown Project name in a day file is kept as written and offered for adding")
    func unknownNames() throws {
        let fixture = Fixture(now: "2026-12-01 15:00")
        fixture.write("projects.md", Self.projectsFile)
        fixture.write("2026-12-01.md", """
            - 09:10 [Side Quest] spike
            - 10:00 [worklog] hotkey
            - 11:00 [Old Thing] wrap-up
            - 12:00 [side quest] more
            - 13:00 [Mystery]

            """)
        let log = try fixture.folder.today()
        #expect(log.entries.map(\.project) == ["Side Quest", "worklog", "Old Thing", "side quest", "Mystery"])
        #expect(try fixture.folder.unknownProjects(in: log) == ["Side Quest", "Mystery"])
        try fixture.folder.addProject("Side Quest")
        #expect(try fixture.folder.unknownProjects(in: log) == ["Mystery"])
    }
}
