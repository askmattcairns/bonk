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
            let log = try today()
            let clockStart = max(hours.start, log.entries.last?.time ?? hours.start)
            let away = log.away + [ongoingAway()].compactMap { $0 }
            if var due = date(of: clockStart, on: now)?.addingTimeInterval(settings.bonkInterval) {
                due = due.addingTimeInterval(TimeInterval(awayMinutes(after: clockStart, before: due, in: away) * 60))
                if let snoozedUntil, snoozedUntil > now { due = max(due, snoozedUntil) }
                if due <= end { return due }
            }
        }
        return nextWorkingDay(after: now)
            .flatMap { date(of: hours.start, on: $0) }?
            .addingTimeInterval(settings.bonkInterval)
    }

    /// Away time that holds back a Bonk due at `due` on a clock started at `clockStart`:
    /// each Away period that begins before the (pushed-back) due time pushes it back
    /// by the part of it after `clockStart`. Away after the Bonk came due changes nothing.
    private func awayMinutes(after clockStart: TimeOfDay, before due: Date, in away: [AwayPeriod]) -> Int {
        var dueMinutes = TimeOfDay(due, in: calendar).minutes
        var counted = clockStart.minutes  // Away periods may overlap; count each minute once.
        var total = 0
        for period in away.sorted(by: { $0.start < $1.start }) where period.start.minutes < dueMinutes {
            let from = max(period.start.minutes, counted)
            let to = period.end.minutes
            if to > from {
                total += to - from
                dueMinutes += to - from
                counted = to
            }
        }
        return total
    }

    /// The Away period still going on: the Mac has been inactive for at least the
    /// Away threshold and hasn't come back yet. It runs up to now.
    func ongoingAway() -> AwayPeriod? {
        let now = clock()
        guard let since = activity?.inactiveSince, now.timeIntervalSince(since) >= settings.awayThreshold else {
            return nil
        }
        let start = max(since, calendar.startOfDay(for: now))
        return AwayPeriod(start: TimeOfDay(start, in: calendar), end: TimeOfDay(now, in: calendar))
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
