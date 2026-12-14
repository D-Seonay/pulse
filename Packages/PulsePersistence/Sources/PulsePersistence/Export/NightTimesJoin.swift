import Foundation
import PulseDomain

/// Recolle sur chaque score l'endormissement et le réveil de sa nuit, au moment de l'export. Une nuit est rattachée au jour
/// de son réveil (`NightSleep.day`), comme le score. Un score sans nuit (cache vidé, nuit plus vieille que le cache) garde
/// ses heures vides.
enum NightTimesJoin {
    /// `keys` : la clé de jour civile de chaque score (#291), par identifiant. Un score écrit dans un autre fuseau porte minuit de
    /// ce fuseau, qui tombe un autre jour dans celui de l'export : sa clé dit son vrai jour. Sans clé, le jour de `day` dans le
    /// fuseau de l'export.
    static func fill(_ recoveries: [DailyRecovery], keys: [UUID: String] = [:], with nights: [NightSleep],
                     calendar: Calendar) -> [DailyRecovery] {
        guard !nights.isEmpty else { return recoveries }
        var byDay: [String: NightSleep] = [:]
        for night in nights { byDay[DayKey.key(for: night.day, calendar: calendar)] = night }
        return recoveries.map { recovery in
            let key = keys[recovery.id] ?? DayKey.key(for: recovery.day, calendar: calendar)
            guard let night = byDay[key] else { return recovery }
            var filled = recovery
            filled.fellAsleep = night.fellAsleep
            filled.wokeUp = night.wokeUp
            return filled
        }
    }
}
