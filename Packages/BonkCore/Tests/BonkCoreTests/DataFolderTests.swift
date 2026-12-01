import Foundation
import Testing
import BonkCore

@Suite("DataFolder")
struct DataFolderTests {
    @Test("reports the Bonk version shared by the app and the CLI")
    func version() {
        #expect(DataFolder.version == "0.1.0")
    }
}
