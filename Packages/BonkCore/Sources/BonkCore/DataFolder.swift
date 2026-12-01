import Foundation

/// The BonkCore facade: the data folder holding the Log (one day file per date),
/// `inbox.md` and `projects.md`. The app and the CLI go through this type only.
public struct DataFolder: Sendable {
    /// Bonk's version, shown by `bonk --version` and the menu-bar app.
    public static let version = "0.1.0"

    public let url: URL

    public init(url: URL) {
        self.url = url
    }
}
