import Foundation

/// The bedtime reminder texts: the title gives the recommended bedtime, the body the reason for the evening.
public enum BedtimeReminderText {
    /// « Au lit avant 22:45 ».
    public static func title(bedtime: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: bedtime)
        let clock = SleepPlan.clockText(minutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
        return String(localized: "Au lit avant \(clock)", bundle: .module)
    }

    /// The sleep debt from which the reminder mentions it: one hour.
    public static let debtThresholdMinutes = 60

    /// The 7-night debt (from one hour up) or last night's short night, and tomorrow's session first; with none of these, the target
    /// wake time.
    public static func body(goalMinutes: Int, wakeMinutes: Int, shortNightMinutes: Int?, sessionName: String?,
                            debtMinutes: Int? = nil) -> String {
        let goal = duration(minutes: goalMinutes)
        if let debt = debtMinutes.map(duration(minutes:)) {
            guard let sessionName else {
                return String(localized: "\(debt) de retard sur 7 nuits : vise tes \(goal) cette nuit.", bundle: .module)
            }
            return String(localized: "\(debt) de retard sur 7 nuits et séance \(sessionName) demain : vise tes \(goal).", bundle: .module)
        }
        switch (shortNightMinutes.map(duration(minutes:)), sessionName) {
        case let (short?, session?):
            return String(localized: "Nuit courte hier (\(short)) et séance \(session) demain : vise tes \(goal).", bundle: .module)
        case let (short?, nil):
            return String(localized: "Nuit courte hier (\(short)) : vise tes \(goal) cette nuit.", bundle: .module)
        case let (nil, session?):
            return String(localized: "Séance \(session) demain : vise tes \(goal) de sommeil.", bundle: .module)
        case (nil, nil):
            let wake = SleepPlan.clockText(minutes: wakeMinutes)
            return String(localized: "Pour tes \(goal) de sommeil avant le réveil de \(wake).", bundle: .module)
        }
    }

    /// « 8 h », « 6 h 10 », « 7 h 05 », « 45 min », like `PulseFormat.duration` (which PulseServices cannot see).
    public static func duration(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 {
            return String(localized: "\(rest) min", bundle: .module)
        }
        if rest == 0 {
            return String(localized: "\(hours) h", bundle: .module)
        }
        let padded = rest < 10 ? "0\(rest)" : "\(rest)"
        return String(localized: "\(hours) h \(padded)", bundle: .module)
    }
}
