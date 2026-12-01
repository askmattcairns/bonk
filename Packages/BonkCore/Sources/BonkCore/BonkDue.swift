import Foundation

extension DataFolder {
    /// When the next Bonk is due. A date at or before now means a Bonk is due now
    /// (it stays due until an Entry is made, or work hours end).
    ///
    /// The Bonk clock starts at the later of today's last Entry and the work-hours
    /// start, and the Bonk is due one Bonk interval later. Bonks only fall within
    /// work hours on working days: one that would fall after today's work hours
    /// (or on a day off) moves to an interval after the next working day's start.
    ///
    /// - Parameter snoozedUntil: when the current Snooze ends, if one is running.
    ///   A Snooze postpones the Bonk to its end but never brings it forward; one
    ///   that has already ended is ignored. Snooze state lives with the caller
    ///   (the app keeps it in memory), not in the data folder.
    /// - Returns: nil only if no weekday is a working day.
    public func nextBonk(snoozedUntil: Date? = nil) throws -> Date? {
        let now = clock()
        let hours = settings.workHours
        if isWorkingDay(now), let end = date(of: hours.end, on: now), now <= end {
            let clockStart = max(hours.start, try today().entries.last?.time ?? hours.start)
            // Seam for Away (#8): Away time since clockStart will push this later.
            if var due = date(of: clockStart, on: now)?.addingTimeInterval(settings.bonkInterval) {
                if let snoozedUntil, snoozedUntil > now { due = max(due, snoozedUntil) }
                if due <= end { return due }
            }
        }
        return nextWorkingDay(after: now)
            .flatMap { date(of: hours.start, on: $0) }?
            .addingTimeInterval(settings.bonkInterval)
    }

    private func isWorkingDay(_ date: Date) -> Bool {
        settings.workHours.weekdays.contains(calendar.component(.weekday, from: date))
    }

    private func nextWorkingDay(after date: Date) -> Date? {
        var day = calendar.startOfDay(for: date)
        for _ in 0..<7 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = next
            if isWorkingDay(day) { return day }
        }
        return nil
    }

    private func date(of time: TimeOfDay, on day: Date) -> Date? {
        calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day)
    }
}
