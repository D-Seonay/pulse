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
        case .sleep: recovery.asleepMinutes.map(Double.init)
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
    /// Le nombre de lendemains tagués et d'autres matins où cette mesure existe.
    public var taggedCount: Int
    public var otherCount: Int

    public var id: TagImpactMetric { metric }

    public init(metric: TagImpactMetric, taggedMean: Double, otherMean: Double, relativeChange: Double, effectSize: Double,
                taggedCount: Int, otherCount: Int) {
        self.metric = metric
        self.taggedMean = taggedMean
        self.otherMean = otherMean
        self.relativeChange = relativeChange
        self.effectSize = effectSize
        self.taggedCount = taggedCount
        self.otherCount = otherCount
    }

    /// Vrai quand l'écart dépasse nettement la variabilité habituelle : sinon « peu d'effet ».
    public var isNotable: Bool { abs(effectSize) >= TagImpactAnalyzer.notableEffectSize }

    /// Vrai quand l'écart va dans le mauvais sens (VFC, score ou sommeil plus bas, FC au repos plus haute).
    public var isUnfavorable: Bool { metric.higherIsBetter ? taggedMean < otherMean : taggedMean > otherMean }
}

/// Ce qu'un tag change, en moyenne, au lendemain. Sans assez de soirées des deux côtés, `effects` est vide.
public struct TagImpact: Sendable, Equatable, Identifiable {
    public var tag: JournalTag
    /// Les soirées taguées suivies d'un matin mesuré, et les autres matins mesurés de la période.
    public var taggedCount: Int
    public var otherCount: Int
    public var effects: [TagImpactEffect]

    public var id: JournalTag { tag }

    public init(tag: JournalTag, taggedCount: Int, otherCount: Int, effects: [TagImpactEffect]) {
        self.tag = tag
        self.taggedCount = taggedCount
        self.otherCount = otherCount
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

/// Relie les tags du soir aux mesures du lendemain, sans rien en déduire : une moyenne, son nombre d'occurrences, et seulement
/// au-delà d'un minimum. Les matins estimés (check-in sans montre) ne comptent pas : seuls les matins mesurés.
/// Les « autres matins » sont tous les matins mesurés qui ne suivent pas une soirée portant ce tag, journal rempli ou non.
public enum TagImpactAnalyzer {
    /// Il faut au moins ce nombre de lendemains tagués, et d'autres matins, pour comparer.
    public static let minimumCount = 5
    /// La période lue, en jours.
    public static let windowDays = 90
    /// Au-delà d'une demi-variabilité habituelle, l'écart est dit net.
    public static let notableEffectSize = 0.5
    /// La taille d'effet donnée quand les autres matins ne varient pas du tout.
    static let saturatedEffectSize = 99.0

    /// Un résultat par tag porté au moins une fois, le plus marqué d'abord, puis ceux sans assez de données (les plus
    /// avancés d'abord).
    public static func impacts(entries: [JournalEntry], recoveries: [DailyRecovery], calendar: Calendar) -> [TagImpact] {
        var mornings: [Date: DailyRecovery] = [:]
        for recovery in recoveries where !recovery.isEstimated {
            mornings[calendar.startOfDay(for: recovery.day)] = recovery
        }
        var taggedMornings: [JournalTag: Set<Date>] = [:]
        for entry in entries {
            guard let morning = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: entry.day)) else { continue }
            for tag in entry.tags { taggedMornings[tag, default: []].insert(morning) }
        }
        let results = JournalTag.allCases.compactMap { tag -> TagImpact? in
            guard let tagged = taggedMornings[tag] else { return nil }
            let taggedRecoveries = tagged.compactMap { mornings[$0] }
            let otherRecoveries = mornings.filter { !tagged.contains($0.key) }.map(\.value)
            var impact = TagImpact(tag: tag, taggedCount: taggedRecoveries.count, otherCount: otherRecoveries.count, effects: [])
            if impact.hasEnoughData {
                impact.effects = TagImpactMetric.allCases.compactMap { effect($0, tagged: taggedRecoveries, others: otherRecoveries) }
            }
            return impact
        }
        return results.sorted(by: isShownBefore)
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
        let effectSize: Double
        if spread > 0 {
            effectSize = (taggedMean - otherMean) / spread
        } else {
            // Des autres matins tous identiques : la moindre différence est nette.
            effectSize = taggedMean == otherMean ? 0 : (taggedMean > otherMean ? saturatedEffectSize : -saturatedEffectSize)
        }
        return TagImpactEffect(metric: metric, taggedMean: taggedMean, otherMean: otherMean,
                               relativeChange: (taggedMean - otherMean) / otherMean, effectSize: effectSize,
                               taggedCount: taggedValues.count, otherCount: otherValues.count)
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
