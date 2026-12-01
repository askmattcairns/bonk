import Foundation

/// The user's settings. They live in app preferences (shared with the CLI),
/// not in the data folder. Defaults are the v1 spec's.
public struct Settings: Hashable, Sendable {
    public var workHours: WorkHours
    /// Time after the last Entry before a Bonk fires.
    public var bonkInterval: TimeInterval
    /// Idle or locked time after which the Mac counts as Away.
    public var awayThreshold: TimeInterval
    /// Away time after which the next Bonk shows the Resume.
    public var longBreakThreshold: TimeInterval
    /// Where Project suggestions look for git repositories.
    public var scanRoot: String
    /// The global hotkey that opens the capture panel.
    public var hotKey: HotKeyCombo
    /// The chosen data folder path (a leading `~` is expanded); nil for the default.
    /// `BONK_DIR` overrides it: see `DataFolder.location`.
    public var dataFolder: String?
    /// Whether the app opens at login.
    public var launchAtLogin: Bool

    public init(
        workHours: WorkHours = WorkHours(),
        bonkInterval: TimeInterval = 60 * 60,
        awayThreshold: TimeInterval = 15 * 60,
        longBreakThreshold: TimeInterval = 2 * 60 * 60,
        scanRoot: String = "~/code",
        hotKey: HotKeyCombo = .default,
        dataFolder: String? = nil,
        launchAtLogin: Bool = true
    ) {
        self.workHours = workHours
        self.bonkInterval = bonkInterval
        self.awayThreshold = awayThreshold
        self.longBreakThreshold = longBreakThreshold
        self.scanRoot = scanRoot
        self.hotKey = hotKey
        self.dataFolder = dataFolder
        self.launchAtLogin = launchAtLogin
    }
}

// MARK: - Preferences

/// Settings are stored one key per setting in the app's preferences domain,
/// `com.mattcairns.bonk` (`~/Library/Preferences/com.mattcairns.bonk.plist`).
/// The app is not sandboxed, so the CLI reads the same domain by name; see
/// `Settings.sharedPreferences`. Inspect with `defaults read com.mattcairns.bonk`.
extension Settings {
    /// The app's bundle identifier, which names the shared preferences domain.
    public static let preferencesDomain = "com.mattcairns.bonk"

    /// The shared preferences: `.standard` inside the app (whose own domain it is),
    /// the app's domain by name anywhere else (the CLI).
    public static var sharedPreferences: UserDefaults {
        if Bundle.main.bundleIdentifier == preferencesDomain { return .standard }
        return UserDefaults(suiteName: preferencesDomain) ?? .standard
    }

    enum Key {
        static let weekdays = "workDays"
        static let start = "workStart"
        static let end = "workEnd"
        static let bonkInterval = "bonkIntervalMinutes"
        static let awayThreshold = "awayThresholdMinutes"
        static let longBreakThreshold = "resumeThresholdMinutes"
        static let scanRoot = "scanRoot"
        static let hotKeyCode = "hotKeyCode"
        static let hotKeyModifiers = "hotKeyModifiers"
        static let hotKeyName = "hotKeyName"
        static let dataFolder = "dataFolder"
        static let launchAtLogin = "launchAtLogin"
    }

    /// Reads Settings from a preferences domain; anything missing or unreadable
    /// takes its default.
    public init(preferences: UserDefaults) {
        self.init()
        let p = preferences
        if let days = p.array(forKey: Key.weekdays) as? [Int] {
            workHours.weekdays = Set(days.filter { (1...7).contains($0) })
        }
        if let start = p.string(forKey: Key.start).flatMap(TimeOfDay.init(text:)) { workHours.start = start }
        if let end = p.string(forKey: Key.end).flatMap(TimeOfDay.init(text:)) { workHours.end = end }
        if let minutes = p.minutes(Key.bonkInterval) { bonkInterval = minutes }
        if let minutes = p.minutes(Key.awayThreshold) { awayThreshold = minutes }
        if let minutes = p.minutes(Key.longBreakThreshold) { longBreakThreshold = minutes }
        if let root = p.string(forKey: Key.scanRoot), !root.isEmpty { scanRoot = root }
        if let code = p.object(forKey: Key.hotKeyCode) as? Int,
           let modifiers = p.object(forKey: Key.hotKeyModifiers) as? Int,
           let name = p.string(forKey: Key.hotKeyName) {
            hotKey = HotKeyCombo(keyCode: UInt32(clamping: code), modifiers: UInt32(clamping: modifiers), key: name)
        }
        if let folder = p.string(forKey: Key.dataFolder), !folder.isEmpty { dataFolder = folder }
        if let launch = p.object(forKey: Key.launchAtLogin) as? Bool { launchAtLogin = launch }
    }

    /// Writes every setting to a preferences domain.
    public func save(to preferences: UserDefaults) {
        let p = preferences
        p.set(workHours.weekdays.sorted(), forKey: Key.weekdays)
        p.set(workHours.start.description, forKey: Key.start)
        p.set(workHours.end.description, forKey: Key.end)
        p.set(Int(bonkInterval / 60), forKey: Key.bonkInterval)
        p.set(Int(awayThreshold / 60), forKey: Key.awayThreshold)
        p.set(Int(longBreakThreshold / 60), forKey: Key.longBreakThreshold)
        p.set(scanRoot, forKey: Key.scanRoot)
        p.set(Int(hotKey.keyCode), forKey: Key.hotKeyCode)
        p.set(Int(hotKey.modifiers), forKey: Key.hotKeyModifiers)
        p.set(hotKey.key, forKey: Key.hotKeyName)
        if let dataFolder {
            p.set(dataFolder, forKey: Key.dataFolder)
        } else {
            p.removeObject(forKey: Key.dataFolder)
        }
        p.set(launchAtLogin, forKey: Key.launchAtLogin)
    }
}

private extension UserDefaults {
    /// A positive whole number of minutes, as seconds.
    func minutes(_ key: String) -> TimeInterval? {
        guard let minutes = object(forKey: key) as? Int, minutes > 0 else { return nil }
        return TimeInterval(minutes * 60)
    }
}

private extension TimeOfDay {
    /// Parses `HH:MM`.
    init?(text: String) {
        let parts = text.split(separator: ":")
        guard parts.count == 2 else { return nil }
        self.init(hour: parts[0], minute: parts[1])
    }
}

// MARK: - Hotkey

/// A global hotkey: a Carbon virtual key code plus Carbon modifier flags, and the
/// key's name for display (BonkCore doesn't import Carbon, so the flags are here).
public struct HotKeyCombo: Hashable, Sendable, CustomStringConvertible {
    public static let command: UInt32 = 0x0100
    public static let shift: UInt32 = 0x0200
    public static let option: UInt32 = 0x0800
    public static let control: UInt32 = 0x1000

    /// ⌃⌥Space, the spec's default.
    public static let `default` = HotKeyCombo(keyCode: 49, modifiers: control | option, key: "Space")

    public var keyCode: UInt32
    public var modifiers: UInt32
    /// The key's name, such as "Space" or "K".
    public var key: String

    public init(keyCode: UInt32, modifiers: UInt32, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    /// Shown in the menu and the settings window, for example "⌃⌥Space".
    public var description: String {
        var text = ""
        if modifiers & Self.control != 0 { text += "⌃" }
        if modifiers & Self.option != 0 { text += "⌥" }
        if modifiers & Self.shift != 0 { text += "⇧" }
        if modifiers & Self.command != 0 { text += "⌘" }
        return text + key
    }
}

/// The days and hours Bonks fire.
public struct WorkHours: Hashable, Sendable {
    /// `Calendar` weekday numbers (1 = Sunday … 7 = Saturday).
    public var weekdays: Set<Int>
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(
        weekdays: Set<Int> = [2, 3, 4, 5, 6],
        start: TimeOfDay = TimeOfDay(hour: 9, minute: 0),
        end: TimeOfDay = TimeOfDay(hour: 17, minute: 30)
    ) {
        self.weekdays = weekdays
        self.start = start
        self.end = end
    }
}
