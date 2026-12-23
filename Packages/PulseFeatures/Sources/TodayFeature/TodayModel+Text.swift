import Foundation
import PulseDesignSystem
import PulseDomain

/// The greeting and the dates of the header, kept apart from the model's state.
extension TodayModel {
    static func greeting(firstName: String?) -> String {
        let name = firstName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else { return String(localized: "Bonjour", bundle: .module) }
        return String(localized: "Bonjour \(name)", bundle: .module)
    }

    /// « lundi 2 novembre », in the time zone of the injected calendar.
    static func dateText(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = PulseLocale.current
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return formatter.string(from: date)
    }

    static func timeText(_ date: Date, calendar: Calendar) -> String {
        PulseDateText.time(date, calendar: calendar)
    }
}
