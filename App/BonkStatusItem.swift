import AppKit
import SwiftUI

/// "Snooze Bonks" in the usual menu, for putting off the next Bonk ahead of time
/// (for example before a meeting).
struct SnoozeMenu: View {
    let bonks: Bonks

    var body: some View {
        Menu(bonks.snoozedUntil.map { "Snoozed until \($0.formatted(date: .omitted, time: .shortened))" }
             ?? "Snooze Bonks") {
            ForEach(Bonks.snoozeChoices, id: \.self) { minutes in
                Button("\(minutes) min") { bonks.snooze(minutes: minutes) }
            }
        }
    }
}

/// The menu-bar icon in its due state. While a Bonk is due it stands in for the
/// usual menu (which is hidden): clicking it opens the capture panel, and
/// right-clicking offers Snooze.
@MainActor
final class BonkStatusItem: NSObject {
    private let bonks: Bonks
    private var item: NSStatusItem?

    init(bonks: Bonks) {
        self.bonks = bonks
        super.init()
        track()
    }

    /// Shows or hides the due icon whenever `bonks.isDue` changes.
    private func track() {
        let isDue = withObservationTracking { bonks.isDue } onChange: { [weak self] in
            Task { @MainActor in self?.track() }
        }
        isDue ? show() : hide()
    }

    /// The usual brain symbol, tinted orange instead of drawn as a monochrome
    /// template, so a due Bonk stands out without changing the icon.
    private static let dueImage: NSImage? = {
        let image = NSImage(systemSymbolName: "brain.filled.head.profile", accessibilityDescription: "Bonk due")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [.systemOrange]))
        image?.isTemplate = false
        return image
    }()

    private func show() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // Without its own autosave name this item shares "Item-0" with the
        // MenuBarExtra, whose removal (isInserted: false) saves "Item-0" as
        // hidden, so the due icon would start hidden too.
        item.autosaveName = "BonkDue"
        item.isVisible = true
        if let button = item.button {
            button.image = Self.dueImage
            button.toolTip = "Bonk: what have you been working on?"
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.item = item
    }

    private func hide() {
        guard let item else { return }
        NSStatusBar.system.removeStatusItem(item)
        self.item = nil
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            bonks.open()
        }
    }

    private func showMenu() {
        guard let item, let button = item.button else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: "Answer Bonk…", action: #selector(answer), keyEquivalent: "").target = self
        menu.addItem(.separator())
        for minutes in Bonks.snoozeChoices {
            let snooze = menu.addItem(withTitle: "Snooze \(minutes) min", action: #selector(snooze(_:)), keyEquivalent: "")
            snooze.target = self
            snooze.tag = minutes
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func answer() { bonks.open() }

    @objc private func snooze(_ sender: NSMenuItem) { bonks.snooze(minutes: sender.tag) }
}
