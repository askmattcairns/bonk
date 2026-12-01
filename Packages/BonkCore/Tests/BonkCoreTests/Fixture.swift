import Foundation
import BonkCore

/// A temporary data folder plus a fake clock, used to drive the facade in tests.
final class Fixture: @unchecked Sendable {
    let url: URL
    let calendar: Calendar
    private let lock = NSLock()
    private var current: Date

    init(now: String = "2026-12-01 10:58") {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("bonk-tests-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        self.calendar = calendar
        current = Fixture.date(now, calendar: calendar)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    var folder: DataFolder {
        DataFolder(url: url, clock: { [self] in now }, calendar: calendar)
    }

    var now: Date {
        lock.withLock { current }
    }

    /// Moves the fake clock to `text` (`yyyy-MM-dd HH:mm`, local time).
    func set(_ text: String) {
        lock.withLock { current = Fixture.date(text, calendar: calendar) }
    }

    func write(_ name: String, _ contents: String) {
        try! Data(contents.utf8).write(to: url.appendingPathComponent(name))
    }

    func read(_ name: String) -> String? {
        try? String(contentsOf: url.appendingPathComponent(name), encoding: .utf8)
    }

    static func date(_ text: String, calendar: Calendar) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: text)!
    }
}
