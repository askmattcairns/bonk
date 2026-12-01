import Foundation
import Testing
import BonkCore

@Suite("DataFolder")
struct DataFolderTests {
    @Test("reports the Bonk version shared by the app and the CLI")
    func version() {
        #expect(DataFolder.version == "0.1.0")
    }

    @Test("defaults to iCloud Drive/Bonk")
    func defaultLocation() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        let url = DataFolder.location(environment: [:], home: home)
        #expect(url.path == "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/Bonk")
    }

    @Test("BONK_DIR overrides the location, with ~ expanded")
    func bonkDirOverride() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        #expect(DataFolder.location(environment: ["BONK_DIR": "/tmp/bonk"], home: home).path == "/tmp/bonk")
        #expect(DataFolder.location(environment: ["BONK_DIR": "~/Notes/Bonk"], home: home).path
            == "/Users/someone/Notes/Bonk")
        #expect(DataFolder.location(environment: ["BONK_DIR": ""], home: home).path
            == "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/Bonk")
    }

    @Test("uses the data folder chosen in Settings, with ~ expanded")
    func configuredLocation() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        #expect(DataFolder.location(environment: [:], home: home, configured: "/Volumes/Notes/Bonk").path
            == "/Volumes/Notes/Bonk")
        #expect(DataFolder.location(environment: [:], home: home, configured: "~/Dropbox/Bonk").path
            == "/Users/someone/Dropbox/Bonk")
        #expect(DataFolder.location(environment: [:], home: home, configured: "").path
            == "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/Bonk")
    }

    @Test("BONK_DIR wins over the data folder chosen in Settings")
    func bonkDirBeatsConfigured() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        #expect(DataFolder.location(environment: ["BONK_DIR": "/tmp/bonk"], home: home, configured: "~/Dropbox/Bonk").path
            == "/tmp/bonk")
    }

    @Test("takes the spec's default Settings unless told otherwise")
    func defaultSettings() {
        let settings = DataFolder(url: URL(fileURLWithPath: "/tmp/unused")).settings
        #expect(settings.workHours.weekdays == [2, 3, 4, 5, 6])
        #expect(settings.workHours.start == TimeOfDay(hour: 9, minute: 0))
        #expect(settings.workHours.end == TimeOfDay(hour: 17, minute: 30))
        #expect(settings.bonkInterval == 60 * 60)
        #expect(settings.awayThreshold == 15 * 60)
        #expect(settings.longBreakThreshold == 2 * 60 * 60)
        #expect(settings.scanRoot == "~/code")
    }
}
