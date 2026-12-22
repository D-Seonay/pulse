import Foundation
import PulseDomain

/// Une baisse proposée des charges d'un exercice : après une pause, sur un plateau, ou après deux séances de suite sous la
/// fourchette.
public struct LoadDrop: Sendable, Equatable, Codable {
    public enum Reason: Sendable, Equatable, Codable {
        /// Une reprise après `weeks` semaines pleines sans l'exercice.
        case layoff(weeks: Int)
        /// Deux séances de suite où le bas de la fourchette n'a pas été atteint.
        case misses
        /// Un plateau (`PlateauDetector`, dans PulseServices) : le meilleur 1RM estimé n'est plus dépassé.
        case plateau
        /// La première séance de l'exercice après la guérison d'une douleur qui l'avait écarté (#245).
        case painReturn
        /// The first session of the exercise after a training break taken for illness (`TrainingBreak`).
        case illnessReturn
    }

    public var reason: Reason
    /// La baisse en pour cent : 15 pour −15 %.
    public var percent: Int

    public init(reason: Reason, percent: Int) {
        self.reason = reason
        self.percent = percent
    }

    /// Le facteur des charges : 0,85 pour −15 %.
    public var factor: Double { 1 - Double(percent) / 100 }

    /// « Reprise après 6 semaines : −5 % », « Plateau : on repart un peu plus léger, −10 % », « Deux séances sous la
    /// fourchette : −5 % ». Une pause de 29 à 34 jours, quatre semaines pleines mais au-delà de la règle, se dit « Reprise
    /// après plus de 4 semaines ».
    public var text: String {
        switch reason {
        case .layoff(let weeks) where weeks * 7 < LoadDropRule.layoffDays:
            String(localized: "Reprise après plus de 4 semaines : −\(percent) %", bundle: .module)
        case .layoff(let weeks):
            String(localized: "Reprise après \(weeks) semaines : −\(percent) %", bundle: .module)
        case .misses:
            String(localized: "Deux séances sous la fourchette : −\(percent) %", bundle: .module)
        case .plateau:
            String(localized: "Plateau : on repart un peu plus léger, −\(percent) %", bundle: .module)
        case .painReturn:
            String(localized: "Reprise après ta douleur : −\(percent) %", bundle: .module)
        case .illnessReturn:
            String(localized: "Reprise après ta pause maladie : −\(percent) %", bundle: .module)
        }
    }
}

/// Quand et de combien baisser les charges proposées d'un exercice. Pur : l'historique est lu avant l'appel.
///
/// **Reprise** (issue #149, barème d'Overload `SPEC.md` §7.10). La pause se compte en jours de calendrier (`calendarDays`)
/// depuis la dernière séance avec l'exercice (décharge comprise) :
///
/// | Pause                    | Baisse |
/// |--------------------------|--------|
/// | 4 semaines (28 jours) ou moins | aucune |
/// | plus de 4, jusqu'à 8 sem. | −5 %   |
/// | plus de 8, jusqu'à 12 sem. | −10 % |
/// | plus de 12, jusqu'à 16 sem. | −15 % |
/// | plus de 16 semaines      | −20 %  |
///
/// La force maximale se garde presque intacte pendant environ quatre semaines d'arrêt, puis se perd avec la durée de l'arrêt
/// (Bosquet et al. 2013) ; la double progression remonte vite.
///
/// **Plateau.** Quand `PlateauDetector` (PulseServices) voit un plateau sur l'exercice, ses charges baissent de 10 % et les
/// répétitions repartent du bas de la fourchette : une décharge de l'exercice seul, heuristique (Bell et al. 2023, sans valeur
/// validée). Le détecteur écarte déjà les séances en fatigue ou en décharge, et repart de la séance qui a reçu cette baisse.
///
/// **Échecs répétés.** Une séance « sous la fourchette » a au moins une série de travail ou à l'échec (ni échauffement, ni
/// dégressive, ni série sans répétitions saisies) sous sa propre cible : les répétitions proposées ce jour-là, ou le bas de la
/// fourchette de sa série dans la routine d'aujourd'hui s'il est plus bas. Un squat fait en 5 × 5 n'échoue donc pas quand la
/// fourchette du jour est 8–12 (exercice ajouté en séance, changement de programme). Une série sans répétitions proposées
/// (importée, exercice tenu) ne dit pas sa cible : elle n'est pas comptée. Deux séances de suite ainsi, hors décharge : −5 %,
/// ou −10 % quand plus de la moitié des séries comptées ont manqué les deux fois.
/// **Reprise après une douleur** (#245). La première fois qu'un exercice écarté par une douleur revient, après la guérison :
/// −10 %, comme un plateau, le temps de vérifier que la zone tient. Heuristique, sans valeur validée.
///
/// Une reprise passe avant le plateau, qui passe avant les échecs répétés : les séances d'avant la pause ne disent plus
/// grand-chose, et la baisse du plateau couvre celle des échecs. Une pause de plus de quatre semaines garde sa propre baisse,
/// la reprise après une douleur vient juste après.
public enum LoadDropRule {
    /// Au-delà de quatre semaines sans l'exercice (29 jours et plus), la séance est une reprise.
    public static let layoffDays = 29
    static let missPercent = 5
    static let heavyMissPercent = 10
    static let plateauPercent = 10
    static let painReturnPercent = 10
    /// The first session of an exercise after an illness break: −10 %, like a pain return, while the body gets back up to speed.
    /// A heuristic, without a validated value.
    static let illnessReturnPercent = 10

    /// Les jours de calendrier de `start` à `end`, de minuit à minuit dans `calendar` : lundi 19 h puis deux lundis plus tard à
    /// 18 h 30 font 14 jours. La pause des charges proposées et la reprise du plateau se comptent ainsi toutes les deux.
    public static func calendarDays(from start: Date, to end: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }

    /// La baisse d'une reprise après `days` jours sans l'exercice, `nil` jusqu'à quatre semaines.
    public static func layoffPercent(daysSinceLast days: Int) -> Int? {
        switch days {
        case ..<layoffDays: nil
        case ...56: 5
        case ...84: 10
        case ...112: 15
        default: 20
        }
    }

    /// La baisse du jour, ou `nil`. `daysSinceLast` : les jours depuis la dernière séance avec l'exercice ; `recentSets` : les
    /// séries hors échauffement de ses dernières séances hors décharge, de la plus récente à la plus ancienne ; `plateau` :
    /// un plateau est détecté sur l'exercice ; `painReturn` : l'exercice revient après la guérison d'une douleur qui l'avait écarté.
    /// `illnessReturn`: the exercise comes back for the first time after an illness break; it comes right after a layoff.
    /// Pour un exercice tenu, la fourchette se lit en secondes.
    public static func drop(daysSinceLast: Int?, recentSets: [[WorkoutSet]], exercise: RoutineExercise,
                            tracksDuration: Bool, plateau: Bool = false, painReturn: Bool = false,
                            illnessReturn: Bool = false) -> LoadDrop? {
        if let days = daysSinceLast, let percent = layoffPercent(daysSinceLast: days) {
            return LoadDrop(reason: .layoff(weeks: days / 7), percent: percent)
        }
        if illnessReturn { return LoadDrop(reason: .illnessReturn, percent: illnessReturnPercent) }
        if painReturn { return LoadDrop(reason: .painReturn, percent: painReturnPercent) }
        if plateau { return LoadDrop(reason: .plateau, percent: plateauPercent) }
        guard recentSets.count >= 2 else { return nil }
        let tallies = recentSets.prefix(2).map { misses(in: $0, exercise: exercise, tracksDuration: tracksDuration) }
        guard tallies.allSatisfy({ $0.missed > 0 }) else { return nil }
        let heavy = tallies.allSatisfy { 2 * $0.missed > $0.checked }
        return LoadDrop(reason: .misses, percent: heavy ? heavyMissPercent : missPercent)
    }

    /// Les séries comptées d'une séance et celles sous leur cible : les répétitions proposées ce jour-là, ou le bas de la
    /// fourchette de la série *n* de la routine s'il est plus bas. Sans cible enregistrée, la série n'est pas comptée. Un
    /// exercice tenu n'enregistre pas sa durée prévue : aucune de ses séries ne compte.
    static func misses(in sets: [WorkoutSet], exercise: RoutineExercise, tracksDuration: Bool) -> (checked: Int, missed: Int) {
        guard !tracksDuration else { return (0, 0) }
        var checked = 0
        var missed = 0
        for (index, set) in sets.enumerated() where set.setType == .working || set.setType == .failure {
            guard let reached = set.actualReps, let planned = set.plannedReps else { continue }
            checked += 1
            if reached < min(exercise.repRange(forSet: index).lowerBound, planned) { missed += 1 }
        }
        return (checked, missed)
    }

    /// Une baisse de plus de deux fois celle voulue n'est pas proposée : 4 kg → 2 kg ferait −50 % pour une règle à −5 %.
    static let maximumCutRatio = 2.0

    /// `weightKg` baissé de `factor`, arrondi à la charge faisable la plus proche, et au moins un cran plus bas. Inchangé quand
    /// rien ne descend plus : la barre seule, une charge nulle, la plus petite charge de l'appareil (jamais 0 kg), ou un cran
    /// de plus de deux fois la baisse voulue (un petit haltère au pas de 2 kg).
    public static func lower(_ weightKg: Double, factor: Double, incrementKg: Double, rounding: WeightRounding) -> Double {
        let nearest = PlateRounding.nearestLoad(weightKg * factor, increment: incrementKg, rounding: rounding)
        let candidate = nearest < weightKg ? nearest
            : PlateRounding.floorLoad(weightKg - max(incrementKg, 0.01), increment: incrementKg, rounding: rounding)
        let intendedCut = weightKg * (1 - factor)
        guard candidate < weightKg, candidate >= smallestLoad(incrementKg: incrementKg, rounding: rounding),
              weightKg - candidate <= maximumCutRatio * intendedCut + 1e-9 else { return weightKg }
        return candidate
    }

    /// La plus petite charge qui se règle : la barre seule, sinon un cran ; jamais 0 kg.
    private static func smallestLoad(incrementKg: Double, rounding: WeightRounding) -> Double {
        if case .plates(let barKg, _) = rounding, barKg > 0 { return barKg }
        return max(incrementKg, 0.01)
    }

    // swiftlint:disable function_parameter_count
    /// Les séries proposées après la baisse : la série *n* repart de la charge de la série *n* de la dernière fois (la
    /// dernière série faute de mieux), baissée, au bas de sa fourchette, sans hausse. Une série sans charge de référence garde
    /// sa proposition. `nil` quand aucune charge ne baisse : la baisse n'a alors pas lieu d'être dite.
    public static func lowered(_ proposed: [ProposedSet], lastSets: [WorkoutSet], exercise: RoutineExercise, tracksDuration: Bool,
                               drop: LoadDrop, incrementKg: Double, rounding: WeightRounding) -> [ProposedSet]? {
        var anyLowered = false
        let sets = proposed.enumerated().map { index, set -> ProposedSet in
            let reference = lastSets.indices.contains(index) ? lastSets[index] : lastSets.last
            guard let weightKg = reference?.actualWeightKg ?? set.weightKg, weightKg > 0 else { return set }
            let lowered = lower(weightKg, factor: drop.factor, incrementKg: incrementKg, rounding: rounding)
            guard lowered < weightKg else { return set }
            anyLowered = true
            let bottom = exercise.repRange(forSet: index).lowerBound
            return ProposedSet(weightKg: lowered, reps: tracksDuration ? nil : bottom, durationSeconds: tracksDuration ? bottom : nil)
        }
        return anyLowered ? sets : nil
    }
    // swiftlint:enable function_parameter_count
}
