import AppKit
import BonkCore
import SwiftUI

/// A floating panel that takes key focus without activating Bonk, so the app
/// you were in stays frontmost and gets focus back when the panel closes.
final class CapturePanel: NSPanel {
    var onCancel: () -> Void = {}

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 120),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: true)
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Escape.
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

/// Opens and closes the capture panel and owns its state for one capture.
@MainActor
final class CapturePanelController: NSObject, NSWindowDelegate {
    private let folder: () -> DataFolder
    private var panel: CapturePanel?
    private var keyMonitor: Any?
    private var model: CaptureModel?
    /// Called after an Entry closes the day, to offer the Review.
    var onDayClosed: () -> Void = {}

    init(folder: @escaping () -> DataFolder) {
        self.folder = folder
    }

    /// Shows a fresh panel on the screen under the mouse, with the text field focused.
    /// - Parameters:
    ///   - closingDay: the Entry closes the day by default (the Last Bonk, "Close day…").
    ///   - bonk: a Bonk opened the panel, so it shows the Resume if one is due.
    func show(closingDay: Bool = false, bonk: Bool = false) {
        if let panel, panel.isVisible {
            if closingDay { model?.closesDay = true }
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let model = CaptureModel(folder: folder(), closesDay: closingDay, bonk: bonk, dismiss: { [weak self] closedDay in
            self?.close()
            if closedDay { self?.onDayClosed() }
        })
        self.model = model
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let host = NSHostingView(rootView: CaptureView(model: model))
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        position(panel)
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    func close() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        model = nil
    }

    private func makePanel() -> CapturePanel {
        let panel = CapturePanel()
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.close() }
        return panel
    }

    private func position(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { panel.center(); return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.minY + visible.height * 0.62))
    }

    /// Tab toggles Entry/Thought mode and Shift-Tab opens the Project picker;
    /// in the picker, Up and Down move the highlight (a text field would eat them).
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let model = self.model, event.window === self.panel else { return event }
            let modifiers = event.modifierFlags.intersection([.shift, .command, .option, .control])
            if Int(event.keyCode) == 48, !model.isPicking {   // tab
                switch modifiers {
                case []: model.toggleMode(); return nil
                case .shift: model.isPicking = true; return nil
                default: return event
                }
            }
            guard model.isPicking else { return event }
            switch Int(event.keyCode) {
            case 125: model.moveHighlight(by: 1); return nil   // down arrow
            case 126: model.moveHighlight(by: -1); return nil  // up arrow
            default: return event
            }
        }
    }

    /// Clicking away dismisses without recording, like Escape.
    nonisolated func windowDidResignKey(_ notification: Notification) {
        MainActor.assumeIsolated { close() }
    }
}
