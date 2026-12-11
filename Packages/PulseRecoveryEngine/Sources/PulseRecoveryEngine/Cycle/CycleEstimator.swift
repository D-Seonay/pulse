import Foundation

/// Les phases du cycle menstruel que Pulse sait estimer. Seule la phase lutéale change le calcul du score : la VFC y baisse et la
/// FC au repos y monte, sans que ce soit de la fatigue.
public enum CyclePhase: String, Sendable, Equatable, CaseIterable {
    case menstrual
    case follicular
    case ovulation
    case luteal
}

/// Ce que le moteur reçoit du cycle pour un jour : la phase estimée, les phases lutéales des cycles précédents (une plage de
/// jours par cycle, du plus ancien au plus récent), dont les nuits font la ligne de base lutéale, et le premier jour du cycle en
/// cours. Pur : rien n'est lu ici.
public struct CycleContext: Sendable, Equatable {
    public var phase: CyclePhase
    /// Le premier et le dernier jour (à minuit) de la phase lutéale de chaque cycle complet d'avant le cycle en cours.
    public var previousLutealPhases: [ClosedRange<Date>]
    /// Le premier jour (à minuit) des dernières règles. Il ne bouge pas pendant le cycle : la ligne de base lutéale s'y mesure
    /// (`RecoveryCalculator.lutealBaselinePhases`). `nil` : aucune borne (contextes écrits à la main).
    public var currentCycleStart: Date?

    public init(phase: CyclePhase, previousLutealPhases: [ClosedRange<Date>], currentCycleStart: Date? = nil) {
        self.phase = phase
        self.previousLutealPhases = previousLutealPhases
        self.currentCycleStart = currentCycleStart
    }
}

/// L'estimation du cycle à une date, tirée des seuls jours de règles notés dans Apple Santé.
public struct CycleEstimate: Sendable, Equatable {
    /// Le premier jour de chaque règles retenues, à minuit, du plus ancien au plus récent.
    public let periodStarts: [Date]
    /// Le dernier jour noté des dernières règles.
    public let lastPeriodEnd: Date
    /// La longueur retenue du cycle, en jours : la moyenne des derniers cycles complets, 28 sans deux cycles complets.
    public let averageLength: Int
    /// Les cycles complets de longueur plausible : ceux qui comptent dans la moyenne et dans la ligne de base lutéale.
    public let completeCycles: Int
    /// Le jour du cycle, 1 le premier jour des dernières règles.
    public let cycleDay: Int
    /// `nil` sans donnée récente : dernières règles trop anciennes, ou bien au-delà de la longueur attendue (règles suivantes
    /// probablement pas notées).
    public let phase: CyclePhase?
    /// Les phases lutéales des cycles complets d'avant le cycle en cours.
    public let previousLutealPhases: [ClosedRange<Date>]

    public var lastPeriodStart: Date? { periodStarts.last }

    /// Ce que le moteur reçoit ; `nil` sans phase.
    public var context: CycleContext? {
        phase.map { CycleContext(phase: $0, previousLutealPhases: previousLutealPhases, currentCycleStart: lastPeriodStart) }
    }
}

/// Estime la phase du cycle d'un jour à partir des jours de règles notés. Une estimation de calendrier, pas une mesure : Pulse
/// n'est pas un outil de suivi du cycle, il s'en sert seulement pour ne pas prendre la phase lutéale pour de la fatigue.
public enum CycleEstimator {
    /// La longueur retenue tant qu'il n'y a pas deux cycles complets.
    public static let defaultLength = 28
    /// La longueur moyenne est ramenée dans cette plage.
    public static let plausibleLengths = 21...40
    /// Un cycle hors de cette plage ne compte pas : plus long, des règles n'ont sans doute pas été notées entre les deux.
    static let countedLengths = 18...45
    /// Les derniers cycles complets dont la longueur fait la moyenne.
    static let averagedCycles = 6
    /// La phase lutéale dure environ 14 jours : l'ovulation tombe vers la longueur du cycle moins 14.
    public static let lutealLength = 14
    /// L'ovulation couvre son jour estimé, plus ou moins ce nombre de jours.
    public static let ovulationMargin = 1
    /// Des dernières règles plus anciennes que ça ne disent plus rien de la phase du jour.
    public static let staleAfterDays = 60
    /// Au-delà de la longueur attendue plus cette marge, la phase n'est plus estimée : les règles suivantes n'ont sans doute pas
    /// été notées.
    static let lateMarginDays = 7
    /// Deux jours de règles séparés d'au plus ce nombre de jours appartiennent aux mêmes règles.
    static let periodGapDays = 3
    /// De nouvelles règles ne commencent pas moins de ce nombre de jours après les précédentes : un saignement plus tôt (spotting)
    /// n'ouvre pas de cycle.
    static let minimumDaysBetweenPeriods = 15
    /// Les jours de règles à relire dans Apple Santé : assez pour la moyenne des six derniers cycles.
    public static let readWindowDays = 300

    /// L'estimation à `day` ; `nil` sans aucun jour de règles jusqu'à ce jour.
    public static func estimate(flowDays: [Date], on day: Date, calendar: Calendar) -> CycleEstimate? {
        let today = calendar.startOfDay(for: day)
        let days = Set(flowDays.map { calendar.startOfDay(for: $0) }).filter { $0 <= today }.sorted()
        let periods = periods(of: days, calendar: calendar)
        guard let last = periods.last, let sinceStart = Self.days(from: last.start, to: today, calendar: calendar) else {
            return nil
        }
        let cycles = zip(periods, periods.dropFirst()).compactMap { previous, next -> (start: Date, length: Int)? in
            guard let length = Self.days(from: previous.start, to: next.start, calendar: calendar),
                  countedLengths.contains(length) else { return nil }
            return (previous.start, length)
        }
        let length = averageLength(cycles.map(\.length))
        let cycleDay = sinceStart + 1
        let periodDays = (Self.days(from: last.start, to: last.end, calendar: calendar) ?? 0) + 1
        let phase = sinceStart > staleAfterDays ? nil : phase(cycleDay: cycleDay, periodDays: periodDays, length: length)
        let luteal = cycles.compactMap { lutealPhase(start: $0.start, length: $0.length, calendar: calendar) }
        return CycleEstimate(periodStarts: periods.map(\.start), lastPeriodEnd: last.end, averageLength: length,
                             completeCycles: cycles.count, cycleDay: cycleDay, phase: phase, previousLutealPhases: luteal)
    }

    /// La phase d'un jour du cycle : les règles notées, puis la phase folliculaire, l'ovulation (longueur − 14, ± 1 jour) et la
    /// phase lutéale jusqu'à la longueur attendue plus la marge.
    static func phase(cycleDay: Int, periodDays: Int, length: Int) -> CyclePhase? {
        let ovulationDay = length - lutealLength
        if cycleDay <= periodDays { return .menstrual }
        if cycleDay < ovulationDay - ovulationMargin { return .follicular }
        if cycleDay <= ovulationDay + ovulationMargin { return .ovulation }
        if cycleDay <= length + lateMarginDays { return .luteal }
        return nil
    }

    /// 28 jours sous deux cycles complets ; sinon la moyenne des six derniers, arrondie et ramenée entre 21 et 40 jours.
    static func averageLength(_ lengths: [Int]) -> Int {
        guard lengths.count >= 2 else { return defaultLength }
        let recent = lengths.suffix(averagedCycles)
        let mean = Int((Double(recent.reduce(0, +)) / Double(recent.count)).rounded())
        return min(max(mean, plausibleLengths.lowerBound), plausibleLengths.upperBound)
    }

    /// La phase lutéale d'un cycle complet : du lendemain de la fin de l'ovulation à la veille des règles suivantes, d'après la
    /// longueur réelle de ce cycle.
    static func lutealPhase(start: Date, length: Int, calendar: Calendar) -> ClosedRange<Date>? {
        let firstOffset = length - lutealLength + ovulationMargin
        guard firstOffset <= length - 1,
              let first = calendar.date(byAdding: .day, value: firstOffset, to: start),
              let last = calendar.date(byAdding: .day, value: length - 1, to: start) else { return nil }
        return first...last
    }

    /// Les règles : des jours rapprochés regroupés, chacune avec son premier et son dernier jour. Un saignement isolé trop tôt
    /// après le début des règles précédentes est ignoré.
    static func periods(of days: [Date], calendar: Calendar) -> [(start: Date, end: Date)] {
        var periods: [(start: Date, end: Date)] = []
        for day in days {
            guard let current = periods.last,
                  let sinceEnd = Self.days(from: current.end, to: day, calendar: calendar),
                  let sinceStart = Self.days(from: current.start, to: day, calendar: calendar) else {
                periods.append((day, day))
                continue
            }
            if sinceEnd <= periodGapDays {
                periods[periods.count - 1].end = day
            } else if sinceStart >= minimumDaysBetweenPeriods {
                periods.append((day, day))
            }
        }
        return periods
    }

    private static func days(from start: Date, to end: Date, calendar: Calendar) -> Int? {
        calendar.dateComponents([.day], from: start, to: end).day
    }
}
