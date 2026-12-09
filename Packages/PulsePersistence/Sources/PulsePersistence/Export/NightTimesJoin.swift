import Foundation
import PulseDomain

/// Recolle sur chaque score l'endormissement et le réveil de sa nuit, au moment de l'export. Une nuit est rattachée au jour
/// de son réveil (`NightSleep.day`), comme le score. Un score sans nuit (cache vidé, nuit plus vieille que le cache) garde
/// ses heures vides.
enum NightTimesJoin {
    static func fill(_ recoveries: [DailyRecovery], with nights: [NightSleep], calendar: Calendar) -> [DailyRecovery] {
        guard !nights.isEmpty else { return recoveries }
        var byDay: [Date: NightSleep] = [:]
        for night in nights { byDay[calendar.startOfDay(for: night.day)] = night }
        return recoveries.map { recovery in
            guard let night = byDay[calendar.startOfDay(for: recovery.day)] else { return recovery }
            var filled = recovery
            filled.fellAsleep = night.fellAsleep
            filled.wokeUp = night.wokeUp
            return filled
        }
    }
}
