import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

extension TodayModel {
    /// The VoiceOver announcement when today's score arrives or changes; `nil` when there is nothing to say: no score for the day, or
    /// the same note shown in the same category. « Ton score est prêt : … » the first time, « Score mis à jour : … » afterwards.
    nonisolated static func scoreAnnouncement(old: TodayScore?, new: TodayScore?) -> String? {
        guard case .scored(let recovery)? = new else { return nil }
        let marker = FactorFormatter.spokenMarker(for: recovery)
        let text = RecoveryCardText.gaugeLabel(recovery: recovery, marker: marker)
        guard case .scored(let previous)? = old else {
            return String(localized: "Ton score est prêt : \(text)", bundle: .module)
        }
        let before = RecoveryCardText.gaugeLabel(recovery: previous, marker: nil)
        guard before != RecoveryCardText.gaugeLabel(recovery: recovery, marker: nil) else { return nil }
        return String(localized: "Score mis à jour : \(text)", bundle: .module)
    }

    /// « Synchro, 8 heures 30 », « Synchro, hier, 8 heures 30 », « Synchro, pas encore »: the displayed word (for Voice
    /// Control) followed by the day when it is not today (`now` given), then the time of the last read spelled out
    /// in full.
    nonisolated static func syncAccessibilityText(lastSync: Date?, calendar: Calendar, now: Date? = nil) -> String {
        guard let lastSync else { return String(localized: "Synchro, pas encore", bundle: .module) }
        let parts = calendar.dateComponents([.hour, .minute], from: lastSync)
        let time = PulseSpoken.clock(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
        if let now, let day = syncDay(lastSync, now: now, calendar: calendar, spoken: true) {
            return String(localized: "Synchro, \(day), \(time)", bundle: .module)
        }
        return String(localized: "Synchro, \(time)", bundle: .module)
    }

    /// The day of the last sync when it is not today: « hier », then « 30 oct. » (« 30 octobre » for VoiceOver);
    /// `nil` on the same day.
    nonisolated static func syncDay(_ date: Date, now: Date, calendar: Calendar, spoken: Bool) -> String? {
        if calendar.isDate(date, inSameDayAs: now) { return nil }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "hier", bundle: .module)
        }
        // A format style, not an expensive `DateFormatter` recreated on every render of the header.
        let style = Date.FormatStyle(locale: PulseLocale.current, calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style.day().month(spoken ? .wide : .abbreviated))
    }

    /// The label of the sync pill.
    var syncAccessibilityText: String {
        Self.syncAccessibilityText(lastSync: lastSync, calendar: environment.calendar, now: environment.now())
    }

    /// The marker of today's score as VoiceOver says it: « estimé », « en calibration, 9 nuits ».
    var spokenMarker: String? {
        scoredToday.flatMap(FactorFormatter.spokenMarker(for:))
    }
}
