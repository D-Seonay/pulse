import Foundation
import PulseDomain

/// La ligne de base lutéale (#243) : en phase lutéale, la VFC et la FC au repos du jour se comparent aux nuits lutéales des deux
/// derniers cycles plutôt qu'aux nuits d'avant, qui mêlent toutes les phases. Faute d'assez de nuits, le calcul habituel reste.
extension RecoveryCalculator {
    /// Les nuits lutéales qu'il faut, au moins, pour une ligne de base lutéale.
    public static let lutealMinimumNights = 6
    /// Les cycles précédents dont ces nuits doivent venir, au moins : un seul cycle dirait ce cycle-là, pas la phase.
    public static let lutealMinimumCycles = 2
    /// Les cycles précédents dont les nuits font la ligne de base : les deux derniers, pas plus. Avec tous ceux de l'historique,
    /// une phase ancienne entrerait puis sortirait de l'historique au fil des jours et la référence bougerait en cours de phase
    /// sans raison physiologique (#278).
    public static let lutealBaselineCycles = 2
    /// Au plus tôt, la phase lutéale de l'avant-dernier cycle commence ce nombre de jours avant le cycle en cours : le dernier
    /// cycle compté dure au plus 45 jours (`CycleEstimator.countedLengths`), et la phase lutéale de celui d'avant s'arrête la
    /// veille de son début et en commence 13 jours avant (14 jours, moins la marge de l'ovulation). 45 + 13 = 58. Une phase plus
    /// ancienne vient d'avant un cycle écarté, des règles non notées le plus souvent : elle n'est pas celle de l'avant-dernier
    /// cycle, et `NightHistory` ne la lirait qu'en partie, de moins en moins chaque jour.
    public static let lutealBaselineReachDays = CycleEstimator.countedLengths.upperBound + CycleEstimator.lutealLength
        - CycleEstimator.ovulationMargin

    /// Les phases lutéales dont les nuits font la ligne de base, de la plus ancienne à la plus récente : les deux dernières parmi
    /// celles qui commencent au plus `lutealBaselineReachDays` jours avant le cycle en cours. Le choix ne bouge pas pendant le
    /// cycle. L'historique des nuits doit les couvrir (`NightHistory` les lit au-delà de ses 60 jours quand il le faut).
    public static func lutealBaselinePhases(of cycle: CycleContext, calendar: Calendar) -> [ClosedRange<Date>] {
        let earliest = cycle.currentCycleStart.flatMap { calendar.date(byAdding: .day, value: -lutealBaselineReachDays, to: $0) }
        let recent = cycle.previousLutealPhases.filter { phase in earliest.map { phase.lowerBound >= $0 } ?? true }
        return Array(recent.suffix(lutealBaselineCycles))
    }

    /// Une nuit d'une phase lutéale précédente, avec le rang de son cycle.
    struct LutealNight {
        var cycle: Int
        var night: NightSample
    }

    /// Les nuits de l'historique tombées dans la phase lutéale d'un des deux derniers cycles ; aucune hors phase lutéale ou sans
    /// cycle.
    func lutealNights(history: [NightSample], cycle: CycleContext?) -> [LutealNight] {
        guard let cycle, cycle.phase == .luteal else { return [] }
        let phases = Self.lutealBaselinePhases(of: cycle, calendar: calendar)
        return history.compactMap { night in
            let day = calendar.startOfDay(for: night.day)
            guard let index = phases.firstIndex(where: { $0.contains(day) }) else { return nil }
            return LutealNight(cycle: index, night: night)
        }
    }

    /// Vrai si les valeurs retenues suffisent : au moins 6 nuits, venues d'au moins 2 cycles.
    static func isEnoughForLutealBaseline(cycles: [Int]) -> Bool {
        cycles.count >= lutealMinimumNights && Set(cycles).count >= lutealMinimumCycles
    }

    /// Les SDNN valides des nuits lutéales, sans celles trop peu mesurées s'il en reste assez ; `nil` si elles ne suffisent pas.
    func lutealHRVNights(_ luteal: [LutealNight]) -> HRVNights? {
        let valid = luteal.filter { $0.night.sdnnMs.map(HRVBaseline.isValid(sdnnMs:)) == true }
        let wellSampled = valid.filter { HRVBaseline.isWellSampled(sampleCount: $0.night.sdnnSampleCount) }
        let kept = Self.isEnoughForLutealBaseline(cycles: wellSampled.map(\.cycle)) ? wellSampled : valid
        guard Self.isEnoughForLutealBaseline(cycles: kept.map(\.cycle)) else { return nil }
        return HRVNights(values: kept.compactMap(\.night.sdnnMs), setAside: valid.count - kept.count, fromCycles: true)
    }

    /// La FC au repos des nuits lutéales lue à `source`, si elle suffit.
    func lutealRestingHeartRates(_ luteal: [LutealNight], source: RestingHeartRateSource?) -> [Double]? {
        let values = luteal.compactMap { item in Self.restingHeartRate(of: item.night, from: source).map { (item.cycle, $0) } }
        guard Self.isEnoughForLutealBaseline(cycles: values.map(\.0)) else { return nil }
        return values.map(\.1)
    }

    /// Ce que l'écran « Pourquoi » dit du cycle ; `nil` sans cycle.
    static func cycleInsight(_ cycle: CycleContext?, hrv: HRVNights, restingHeartRate: RestingHeartRateFactor?) -> CycleInsight? {
        cycle.map {
            CycleInsight(phase: $0.phase, hrvComparedToCycles: hrv.fromCycles && hrv.used > 0,
                         restingHeartRateComparedToCycles: restingHeartRate?.fromCycles == true)
        }
    }
}

/// Ce que le calcul dit du cycle pour l'écran « Pourquoi ».
public struct CycleInsight: Sendable, Equatable {
    public var phase: CyclePhase
    /// Vrai si la VFC du jour a été comparée aux nuits lutéales des cycles précédents.
    public var hrvComparedToCycles: Bool
    /// Vrai si la FC au repos du jour a été comparée aux nuits lutéales des cycles précédents.
    public var restingHeartRateComparedToCycles: Bool

    public init(phase: CyclePhase, hrvComparedToCycles: Bool, restingHeartRateComparedToCycles: Bool) {
        self.phase = phase
        self.hrvComparedToCycles = hrvComparedToCycles
        self.restingHeartRateComparedToCycles = restingHeartRateComparedToCycles
    }
}
