import Foundation
import PulseDomain

/// Joins the raw values of the local store back onto the scores of the synced store, by civil day.
enum RecoveryReadingJoin {
    /// A day without a reading keeps the raw values its synced row still carries (old rows). Two readings for the same day: the
    /// most recent one.
    static func fill(_ recoveries: [(key: String, recovery: DailyRecovery)], with readings: [StoredRecoveryReading],
                     calendar: Calendar) -> [DailyRecovery] {
        let byDay = DayRows.byDay(readings, calendar: calendar)
        return recoveries.map { key, recovery in
            guard let reading = byDay[key]?.first else { return recovery }
            var filled = recovery
            reading.fill(&filled)
            return filled
        }
    }
}
