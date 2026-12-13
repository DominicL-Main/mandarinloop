import Foundation

/// Streaks are computed from local day keys with the learner's calendar, which
/// avoids a UTC midnight reset and stays correct across DST changes.
public enum Streak {

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 1970
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Counts back from today. A missing today still counts a streak that ended
    /// yesterday, so the number does not flip to zero before the learner studies.
    public static func currentStreak(
        activeDays: Set<String>,
        today: Date,
        calendar: Calendar = .current,
        freezes: Int = 1
    ) -> Int {
        var day = calendar.startOfDay(for: today)
        var key = dayKey(for: day, calendar: calendar)
        if !activeDays.contains(key) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
            key = dayKey(for: day, calendar: calendar)
            if !activeDays.contains(key) { return 0 }
        }

        var count = 0
        var freezesLeft = max(0, freezes)
        var missedInARow = 0

        while count < 3650 {
            let value = dayKey(for: day, calendar: calendar)
            if activeDays.contains(value) {
                count += 1
                missedInARow = 0
            } else if freezesLeft > 0 && missedInARow == 0 {
                freezesLeft -= 1
                missedInARow += 1
                // The freeze bridges exactly one day.
            } else {
                break
            }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    public static func longestStreak(activeDays: Set<String>, calendar: Calendar = .current) -> Int {
        let dates = activeDays.compactMap { key -> Date? in
            let parts = key.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            var components = DateComponents()
            components.year = parts[0]
            components.month = parts[1]
            components.day = parts[2]
            return calendar.date(from: components)
        }.map { calendar.startOfDay(for: $0) }.sorted()

        var best = 0
        var run = 0
        var previous: Date?
        for date in dates {
            if let last = previous, let next = calendar.date(byAdding: .day, value: 1, to: last),
               calendar.isDate(next, inSameDayAs: date) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = date
        }
        return best
    }
}
