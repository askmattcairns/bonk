import BonkCore
import SwiftUI

@main
struct BonkApp: App {
    var body: some Scene {
        MenuBarExtra("Bonk", systemImage: "hammer") {
            Text("Bonk \(DataFolder.version)")
            Divider()
            Button("Quit Bonk") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
