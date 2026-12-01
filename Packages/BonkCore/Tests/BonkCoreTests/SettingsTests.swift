import Foundation
import Testing
import BonkCore

@Suite("Settings")
struct SettingsTests {
    /// A throwaway preferences domain, so tests never touch the real one.
    final class Preferences: @unchecked Sendable {
        let name = "bonk-tests-\(UUID().uuidString)"
        let defaults: UserDefaults
        init() { defaults = UserDefaults(suiteName: name)! }
        deinit { defaults.removePersistentDomain(forName: name) }
    }

    @Test("reads the spec's defaults from empty preferences")
    func emptyPreferences() {
        let preferences = Preferences()
        #expect(Settings(preferences: preferences.defaults) == Settings())
    }

    @Test("defaults to ⌃⌥Space, the iCloud data folder and launching at login")
    func newDefaults() {
        let settings = Settings()
        #expect(settings.hotKey == HotKeyCombo(keyCode: 49, modifiers: HotKeyCombo.control | HotKeyCombo.option, key: "Space"))
        #expect(settings.dataFolder == nil)
        #expect(settings.launchAtLogin)
    }

    @Test("reads back every setting it saved")
    func roundTrip() {
        let preferences = Preferences()
        let settings = Settings(
            workHours: WorkHours(weekdays: [1, 7], start: TimeOfDay(hour: 7, minute: 15), end: TimeOfDay(hour: 22, minute: 5)),
            bonkInterval: 45 * 60,
            awayThreshold: 10 * 60,
            longBreakThreshold: 3 * 60 * 60,
            scanRoot: "~/src",
            hotKey: HotKeyCombo(keyCode: 40, modifiers: HotKeyCombo.command | HotKeyCombo.shift, key: "K"),
            dataFolder: "~/Notes/Bonk",
            launchAtLogin: false)
        settings.save(to: preferences.defaults)
        #expect(Settings(preferences: preferences.defaults) == settings)
    }

    @Test("falls back to defaults for values it can't read")
    func unreadable() {
        let preferences = Preferences()
        preferences.defaults.set("25:00", forKey: "workStart")
        preferences.defaults.set("soon", forKey: "workEnd")
        preferences.defaults.set(0, forKey: "bonkIntervalMinutes")
        preferences.defaults.set("ten", forKey: "awayThresholdMinutes")
        preferences.defaults.set("", forKey: "dataFolder")
        #expect(Settings(preferences: preferences.defaults) == Settings())
    }

    @Test("shows a hotkey the way macOS menus do")
    func hotKeyDescription() {
        #expect("\(HotKeyCombo.default)" == "⌃⌥Space")
        #expect("\(HotKeyCombo(keyCode: 40, modifiers: HotKeyCombo.command | HotKeyCombo.shift, key: "K"))" == "⇧⌘K")
    }

    @Test("the configured DataFolder uses the saved folder and Settings, unless BONK_DIR is set")
    func configuredDataFolder() {
        let preferences = Preferences()
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        Settings(bonkInterval: 30 * 60, dataFolder: "~/Dropbox/Bonk").save(to: preferences.defaults)

        let folder = DataFolder.configured(preferences: preferences.defaults, environment: [:], home: home)
        #expect(folder.url.path == "/Users/someone/Dropbox/Bonk")
        #expect(folder.settings.bonkInterval == 30 * 60)

        let overridden = DataFolder.configured(
            preferences: preferences.defaults, environment: ["BONK_DIR": "/tmp/bonk"], home: home)
        #expect(overridden.url.path == "/tmp/bonk")
    }

    @Test("saving the default data folder forgets a chosen one")
    func clearDataFolder() {
        let preferences = Preferences()
        Settings(dataFolder: "/tmp/elsewhere").save(to: preferences.defaults)
        Settings().save(to: preferences.defaults)
        #expect(Settings(preferences: preferences.defaults).dataFolder == nil)
    }
}
