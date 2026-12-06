import Foundation
import PulseDomain

/// Ce qu'on compare au lendemain d'une soirée taguée (issue #141).
public enum TagImpactMetric: String, Sendable, CaseIterable, Identifiable {
    case score
    case hrv
    case restingHeartRate
    case sleep

    public var id: String { rawValue }

    /// Vrai quand une valeur plus haute est meilleure ; faux pour la FC au repos.
    public var higherIsBetter: Bool { self != .restingHeartRate }

    func value(of recovery: DailyRecovery) -> Double? {
        switch self {
        case .score: recovery.score
        case .hrv: recovery.sdnnMs
        case .restingHeartRate: recovery.restingHeartRate
        // Une nuit incomplète (moins de 3 h enregistrées, #197) n'est pas une mesure de sommeil.
        case .sleep: recovery.asleepMinutes.flatMap { SleepGoal.isIncompleteNight(asleepMinutes: $0) ? nil : Double($0) }
        }
    }
}

/// L'écart d'une mesure entre les lendemains d'une soirée taguée et les autres matins.
public struct TagImpactEffect: Sendable, Equatable, Identifiable {
    public var metric: TagImpactMetric
    /// Moyenne des lendemains tagués, et des autres matins.
    public var taggedMean: Double
    public var otherMean: Double
    /// `(taggedMean − otherMean) / otherMean` : −0,14 pour « 14 % plus bas ».
    public var relativeChange: Double
    /// L'écart rapporté à la variabilité habituelle (écart type des autres matins) : la taille d'effet.
    public var effectSize: Double
    /// L'erreur type de l'écart entre les deux moyennes (Welch : `√(s²ₜ/nₜ + s²ₒ/nₒ)`) : ce dont l'écart bougerait par le seul
    /// hasard du tirage, d'autant plus grand que les lendemains sont peu nombreux ou dispersés. 0 quand rien ne varie.
    public var standardError: Double
    /// Le nombre de lendemains tagués et d'autres matins où cette mesure existe.
    public var taggedCount: Int
    public var otherCount: Int

    public var id: TagImpactMetric { metric }

    public init(metric: TagImpactMetric, taggedMean: Double, otherMean: Double, relativeChange: Double, effectSize: Double,
                standardError: Double, taggedCount: Int, otherCount: Int) {
        self.metric = metric
        self.taggedMean = taggedMean
        self.otherMean = otherMean
        self.relativeChange = relativeChange
        self.effectSize = effectSize
        self.standardError = standardError
        self.taggedCount = taggedCount
        self.otherCount = otherCount
    }

    /// Vrai quand l'écart est net : il dépasse la demi-variabilité habituelle (il compte) et au moins deux erreurs types (il ne
    /// tient pas au hasard de quelques matins). Sinon « peu d'effet ».
    public var isNotable: Bool {
        abs(effectSize) >= TagImpactAnalyzer.notableEffectSize
            && abs(taggedMean - otherMean) >= TagImpactAnalyzer.notableStandardErrors * standardError
    }

    /// Vrai quand l'écart va dans le mauvais sens (VFC, score ou sommeil plus bas, FC au repos plus haute).
    public var isUnfavorable: Bool { metric.higherIsBetter ? taggedMean < otherMean : taggedMean > otherMean }
}

/// Avec quels matins un tag est comparé.
public enum ImpactComparison: Sendable, Equatable {
    /// Les lendemains des soirées notées dans le journal sans ce tag (« Rien de particulier » compris) : le groupe de
    /// référence quand il compte au moins `TagImpactAnalyzer.minimumCount` matins.
    case loggedEvenings
    /// Tous les autres matins mesurés, journal rempli ou non : le repli tant qu'il y a trop peu de soirées notées.
    case allMornings
}

/// Ce qu'un tag change, en moyenne, au lendemain. Sans assez de soirées des deux côtés, `effects` est vide.
public struct TagImpact: Sendable, Equatable, Identifiable {
    public var factor: ImpactFactor
    /// Les soirées taguées suivies d'un matin mesuré, et les matins de comparaison.
    public var taggedCount: Int
    public var otherCount: Int
    public var comparison: ImpactComparison
    public var effects: [TagImpactEffect]

    public var id: ImpactFactor { factor }

    public init(factor: ImpactFactor, taggedCount: Int, otherCount: Int, comparison: ImpactComparison = .allMornings,
                effects: [TagImpactEffect]) {
        self.factor = factor
        self.taggedCount = taggedCount
        self.otherCount = otherCount
        self.comparison = comparison
        self.effects = effects
    }

    public var hasEnoughData: Bool {
        taggedCount >= TagImpactAnalyzer.minimumCount && otherCount >= TagImpactAnalyzer.minimumCount
    }

    /// Les écarts nets, le plus fort d'abord.
    public var notableEffects: [TagImpactEffect] {
        effects.filter(\.isNotable).sorted { abs($0.effectSize) > abs($1.effectSize) }
    }

    /// Le plus fort écart, net ou non : ce qui résume le tag.
    public var strongestEffect: TagImpactEffect? {
        effects.max { abs($0.effectSize) < abs($1.effectSize) }
    }
}

/// Relie ce qui marque les soirées (tags saisis ou détectés) aux mesures du lendemain, sans rien en déduire : une moyenne,
/// son nombre d'occurrences, et seulement au-delà d'un minimum. Les matins estimés (check-in sans montre) ne comptent pas.
/// La comparaison se fait avec les lendemains des soirées notées sans ce tag ; tant qu'il y en a moins que le minimum, avec
/// tous les autres matins mesurés (issue #143).
public enum TagImpactAnalyzer {
    /// Il faut au moins ce nombre de lendemains tagués, et de matins de comparaison, pour comparer. 10 et non plus 5 (#200) :
    /// avec 5 matins, le hasard seul franchissait le seuil sur l'une des quatre mesures plus d'une fois sur deux. En dessous,
    /// l'écran dit « pas encore assez de soirées ».
    public static let minimumCount = 10
    /// La période lue, en jours.
    public static let windowDays = 90
    /// Au-delà d'une demi-variabilité habituelle, l'écart est dit net, s'il dépasse aussi `notableStandardErrors` erreurs types.
    public static let notableEffectSize = 0.5
    /// L'écart doit valoir au moins deux erreurs types (#200). Sur un grand échantillon, c'est à peu près le seuil usuel de 5 %
    /// pour une mesure ; à 10 lendemains, le hasard seul le franchit plutôt 7 à 8 fois sur 100, et plus souvent encore sur l'une
    /// des quatre mesures. Les deux conditions s'ajoutent, c'est le choix le plus prudent : un écart n'est dit net que s'il est à
    /// la fois assez grand et assez sûr.
    public static let notableStandardErrors = 2.0
    /// La taille d'effet donnée quand les matins de comparaison ne varient pas du tout.
    static let saturatedEffectSize = 99.0

    /// Un résultat par facteur présent au moins une fois, le plus marqué d'abord, puis ceux sans assez de données (les plus
    /// avancés d'abord).
    public static func impacts(entries: [JournalEntry], sessions: [WorkoutSession] = [], recoveries: [DailyRecovery],
                               calendar: Calendar) -> [TagImpact] {
        var mornings: [Date: DailyRecovery] = [:]
        for recovery in recoveries where !recovery.isEstimated {
            mornings[calendar.startOfDay(for: recovery.day)] = recovery
        }
        func morning(after evening: Date) -> Date? {
            calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: evening))
        }
        let loggedMornings = Set(entries.filter { !$0.isEmpty }.compactMap { morning(after: $0.day) })
        var taggedMornings: [ImpactFactor: Set<Date>] = [:]
        for (evening, factors) in ImpactFactor.evenings(entries: entries, sessions: sessions, calendar: calendar) {
            guard let next = morning(after: evening) else { continue }
            for factor in factors { taggedMornings[factor, default: []].insert(next) }
        }
        let results = ImpactFactor.all.compactMap { factor -> TagImpact? in
            guard let tagged = taggedMornings[factor] else { return nil }
            let taggedRecoveries = tagged.compactMap { mornings[$0] }
            let untagged = mornings.filter { !tagged.contains($0.key) }
            let logged = untagged.filter { loggedMornings.contains($0.key) }
            let comparison: ImpactComparison = logged.count >= minimumCount ? .loggedEvenings : .allMornings
            let others = Array((comparison == .loggedEvenings ? logged : untagged).values)
            var impact = TagImpact(factor: factor, taggedCount: taggedRecoveries.count, otherCount: others.count,
                                   comparison: comparison, effects: [])
            if impact.hasEnoughData {
                impact.effects = TagImpactMetric.allCases.compactMap { effect($0, tagged: taggedRecoveries, others: others) }
            }
            return impact
        }
        return results.sorted(by: isShownBefore)
    }

    /// Les résultats des facteurs présents sur la soirée `evening` qui ont au moins un écart net, le plus marqué d'abord :
    /// ce que l'écran « Pourquoi » dit de la soirée d'hier (issue #145).
    public static func notable(_ impacts: [TagImpact], on evening: Date, entries: [JournalEntry], sessions: [WorkoutSession],
                               calendar: Calendar) -> [TagImpact] {
        let present = ImpactFactor.evenings(entries: entries, sessions: sessions, calendar: calendar)[calendar.startOfDay(for: evening)]
            ?? []
        return impacts.filter { present.contains($0.factor) && !$0.notableEffects.isEmpty }
    }

    private static func isShownBefore(_ lhs: TagImpact, _ rhs: TagImpact) -> Bool {
        if lhs.hasEnoughData != rhs.hasEnoughData { return lhs.hasEnoughData }
        guard lhs.hasEnoughData else { return lhs.taggedCount > rhs.taggedCount }
        let left = lhs.strongestEffect.map { abs($0.effectSize) } ?? 0
        let right = rhs.strongestEffect.map { abs($0.effectSize) } ?? 0
        return left > right
    }

    private static func effect(_ metric: TagImpactMetric, tagged: [DailyRecovery], others: [DailyRecovery]) -> TagImpactEffect? {
        let taggedValues = tagged.compactMap(metric.value)
        let otherValues = others.compactMap(metric.value)
        guard taggedValues.count >= minimumCount, otherValues.count >= minimumCount else { return nil }
        let taggedMean = mean(taggedValues)
        let otherMean = mean(otherValues)
        guard otherMean > 0 else { return nil }
        let spread = standardDeviation(otherValues, mean: otherMean)
        let taggedSpread = standardDeviation(taggedValues, mean: taggedMean)
        let standardError = (taggedSpread * taggedSpread / Double(taggedValues.count)
            + spread * spread / Double(otherValues.count)).squareRoot()
        let effectSize: Double
        if spread > 0 {
            effectSize = (taggedMean - otherMean) / spread
        } else {
            // Des autres matins tous identiques : la moindre différence est nette.
            effectSize = taggedMean == otherMean ? 0 : (taggedMean > otherMean ? saturatedEffectSize : -saturatedEffectSize)
        }
        return TagImpactEffect(metric: metric, taggedMean: taggedMean, otherMean: otherMean,
                               relativeChange: (taggedMean - otherMean) / otherMean, effectSize: effectSize,
                               standardError: standardError, taggedCount: taggedValues.count, otherCount: otherValues.count)
    }

    private static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }

    /// L'écart type de l'échantillon (n − 1).
    private static func standardDeviation(_ values: [Double], mean: Double) -> Double {
        guard values.count > 1 else { return 0 }
        let squares = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return (squares / Double(values.count - 1)).squareRoot()
    }
}
