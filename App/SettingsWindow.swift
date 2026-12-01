import AppKit
import BonkCore
import Carbon.HIToolbox
import SwiftUI

/// Opens the settings window. A plain `NSWindow` rather than a SwiftUI
/// `Settings` scene, which a menu-bar-only app can't reliably bring to the front.
@MainActor
final class SettingsWindowController {
    private let preferences: Preferences
    private var window: NSWindow?

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(preferences: preferences)))
            window.title = "Bonk Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @Bindable var preferences: Preferences

    private var settings: Binding<BonkCore.Settings> { $preferences.settings }

    var body: some View {
        Form {
            Section("Work hours") {
                WeekdayPicker(weekdays: settings.workHours.weekdays)
                DatePicker("Start", selection: time(settings.workHours.start), displayedComponents: .hourAndMinute)
                DatePicker("End", selection: time(settings.workHours.end), displayedComponents: .hourAndMinute)
            }
            Section("Bonks") {
                MinutesField(title: "Bonk interval", seconds: settings.bonkInterval)
                MinutesField(title: "Away after idle or locked for", seconds: settings.awayThreshold)
                MinutesField(title: "Show the Resume after Away for", seconds: settings.longBreakThreshold)
                LabeledContent("Hotkey") { HotKeyRecorder(hotKey: settings.hotKey) }
            }
            Section("Folders") {
                LabeledContent("Data folder") {
                    FolderField(path: settings.dataFolder, placeholder: "iCloud Drive/Bonk (default)", allowsDefault: true)
                }
                if let override = ProcessInfo.processInfo.environment["BONK_DIR"], !override.isEmpty {
                    Text("BONK_DIR is set to \(override), which overrides the data folder.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent("Git scan root") {
                    FolderField(path: Binding(get: { settings.wrappedValue.scanRoot },
                                              set: { settings.wrappedValue.scanRoot = $0 ?? "~/code" }),
                                placeholder: "~/code", allowsDefault: false)
                }
            }
            Section {
                Toggle("Open Bonk at login", isOn: settings.launchAtLogin)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize()
    }

    /// Edits a `TimeOfDay` with a time picker.
    private func time(_ time: Binding<TimeOfDay>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: time.wrappedValue.hour, minute: time.wrappedValue.minute,
                                      second: 0, of: Date()) ?? Date()
            },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                time.wrappedValue = TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
            })
    }
}

/// One toggle per day, Monday first.
private struct WeekdayPicker: View {
    @Binding var weekdays: Set<Int>

    var body: some View {
        LabeledContent("Days") {
            HStack(spacing: 4) {
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                    Toggle(Calendar.current.veryShortWeekdaySymbols[day - 1], isOn: Binding(
                        get: { weekdays.contains(day) },
                        set: { on in if on { weekdays.insert(day) } else { weekdays.remove(day) } }))
                    .toggleStyle(.button)
                    .help(Calendar.current.weekdaySymbols[day - 1])
                }
            }
        }
    }
}

/// A whole number of minutes, at least 1, stored as seconds.
private struct MinutesField: View {
    let title: String
    @Binding var seconds: TimeInterval

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField(title, value: minutes, format: .number)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                Stepper(title, value: minutes, in: 1...24 * 60).labelsHidden()
                Text("min").foregroundStyle(.secondary)
            }
        }
    }

    private var minutes: Binding<Int> {
        Binding(get: { Int(seconds / 60) }, set: { seconds = TimeInterval(max(1, $0) * 60) })
    }
}

/// A folder path with a Choose… button. Paths under home are stored with `~`.
private struct FolderField: View {
    @Binding var path: String?
    let placeholder: String
    let allowsDefault: Bool

    var body: some View {
        HStack {
            Text(path ?? placeholder)
                .foregroundStyle(path == nil ? .secondary : .primary)
                .lineLimit(1).truncationMode(.middle)
                .help(path ?? placeholder)
            Button("Choose…", action: choose)
            if allowsDefault, path != nil {
                Button("Default") { path = nil }
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if let path { panel.directoryURL = URL(fileURLWithPath: (path as NSString).expandingTildeInPath) }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        path = (url.path as NSString).abbreviatingWithTildeInPath
    }
}

/// Shows the hotkey; click, then press a new combination (with ⌘, ⌃ or ⌥).
/// Escape cancels.
private struct HotKeyRecorder: View {
    @Binding var hotKey: HotKeyCombo
    @State private var monitor: Any?

    var body: some View {
        HStack {
            Button(monitor == nil ? hotKey.description : "Press a shortcut…", action: toggle)
                .frame(minWidth: 140)
            if hotKey != .default, monitor == nil {
                Button("Default") { hotKey = .default }
            }
        }
        .onDisappear(perform: stop)
    }

    private func toggle() {
        if monitor != nil { stop(); return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stop()
                return nil
            }
            guard let combo = HotKeyCombo(event) else { return nil }
            hotKey = combo
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

extension HotKeyCombo {
    /// The combination pressed in `event`; nil without ⌘, ⌃ or ⌥.
    init?(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= Self.command }
        if flags.contains(.control) { modifiers |= Self.control }
        if flags.contains(.option) { modifiers |= Self.option }
        guard modifiers != 0 else { return nil }
        if flags.contains(.shift) { modifiers |= Self.shift }
        let key: String
        switch Int(event.keyCode) {
        case kVK_Space: key = "Space"
        case kVK_Return: key = "Return"
        case kVK_Tab: key = "Tab"
        default:
            guard let characters = event.charactersIgnoringModifiers, !characters.isEmpty else { return nil }
            key = characters.uppercased()
        }
        self.init(keyCode: UInt32(event.keyCode), modifiers: modifiers, key: key)
    }

    /// For showing the hotkey next to "New Entry…" in the menu.
    var shortcut: KeyboardShortcut? {
        let equivalent: KeyEquivalent
        switch key {
        case "Space": equivalent = .space
        case "Return": equivalent = .return
        case "Tab": equivalent = .tab
        default:
            guard key.count == 1, let character = key.lowercased().first else { return nil }
            equivalent = KeyEquivalent(character)
        }
        var flags: SwiftUI.EventModifiers = []
        if modifiers & Self.command != 0 { flags.insert(.command) }
        if modifiers & Self.control != 0 { flags.insert(.control) }
        if modifiers & Self.option != 0 { flags.insert(.option) }
        if modifiers & Self.shift != 0 { flags.insert(.shift) }
        return KeyboardShortcut(equivalent, modifiers: flags)
    }
}
