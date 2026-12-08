import Foundation
import PulseDomain

/// La ligne de base lutéale (#243) : en phase lutéale, la VFC et la FC au repos du jour se comparent aux nuits lutéales des cycles
/// précédents plutôt qu'aux nuits d'avant, qui mêlent toutes les phases. Faute d'assez de nuits, le calcul habituel reste.
extension RecoveryCalculator {
    /// Les nuits lutéales qu'il faut, au moins, pour une ligne de base lutéale.
    public static let lutealMinimumNights = 6
    /// Les cycles précédents dont ces nuits doivent venir, au moins : un seul cycle dirait ce cycle-là, pas la phase.
    public static let lutealMinimumCycles = 2

    /// Une nuit d'une phase lutéale précédente, avec le rang de son cycle.
    struct LutealNight {
        var cycle: Int
        var night: NightSample
    }

    /// Les nuits de l'historique tombées dans une phase lutéale des cycles précédents ; aucune hors phase lutéale ou sans cycle.
    func lutealNights(history: [NightSample], cycle: CycleContext?) -> [LutealNight] {
        guard let cycle, cycle.phase == .luteal else { return [] }
        return history.compactMap { night in
            let day = calendar.startOfDay(for: night.day)
            guard let index = cycle.previousLutealPhases.firstIndex(where: { $0.contains(day) }) else { return nil }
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
