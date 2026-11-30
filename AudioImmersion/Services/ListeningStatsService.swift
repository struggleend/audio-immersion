import Foundation

struct DailyListeningStat: Identifiable {
    let id: Date
    let date: Date
    let minutes: Double

    var weekdayLabel: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "E"
        return formatter.string(from: date)
    }
}

enum ListeningStatsService {
    static func todaySeconds(from sessions: [ListeningSession], now: Date = Date()) -> TimeInterval {
        let cal = Calendar.current
        return sessions
            .filter { cal.isDate($0.date, inSameDayAs: now) }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    static func totalSeconds(from sessions: [ListeningSession]) -> TimeInterval {
        sessions.reduce(0) { $0 + $1.durationSeconds }
    }

    static func streakDays(from sessions: [ListeningSession], now: Date = Date()) -> Int {
        let cal = Calendar.current
        let activeDays = Set(
            sessions
                .filter { $0.durationSeconds >= 60 }
                .map { cal.startOfDay(for: $0.date) }
        )
        guard !activeDays.isEmpty else { return 0 }

        var streak = 0
        var checkDay = cal.startOfDay(for: now)

        // If today has not reached 1 minute yet, allow streak to continue from yesterday.
        if !activeDays.contains(checkDay),
           let yesterday = cal.date(byAdding: .day, value: -1, to: checkDay),
           activeDays.contains(yesterday) {
            checkDay = yesterday
        }

        while activeDays.contains(checkDay) {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: checkDay) else { break }
            checkDay = prev
        }
        return streak
    }

    static func last7DaysStats(from sessions: [ListeningSession], now: Date = Date()) -> [DailyListeningStat] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)

        var grouped: [Date: TimeInterval] = [:]
        for session in sessions {
            let day = cal.startOfDay(for: session.date)
            grouped[day, default: 0] += session.durationSeconds
        }

        return (0..<7).reversed().compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let secs = grouped[day] ?? 0
            return DailyListeningStat(id: day, date: day, minutes: secs / 60.0)
        }
    }
}
