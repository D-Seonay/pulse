import Foundation
import PulseDomain

/// What is compared on the morning after a tagged evening (issue #141).
public enum TagImpactMetric: String, Sendable, CaseIterable, Identifiable {
    case score
    case hrv
    case restingHeartRate
    case sleep

    public var id: String { rawValue }

    /// True when a higher value is better; false for resting heart rate.
    public var higherIsBetter: Bool { self != .restingHeartRate }

    func value(of recovery: DailyRecovery) -> Double? {
        switch self {
        case .score: recovery.score
        case .hrv: recovery.sdnnMs
        case .restingHeartRate: recovery.restingHeartRate
        // An incomplete night (less than 3 hours recorded, #197) is not a sleep measurement.
        case .sleep: recovery.asleepMinutes.flatMap { SleepGoal.isIncompleteNight(asleepMinutes: $0) ? nil : Double($0) }
        }
    }
}

/// The gap in a measurement between the mornings after a tagged evening and the other mornings.
public struct TagImpactEffect: Sendable, Equatable, Identifiable {
    public var metric: TagImpactMetric
    /// Mean of the tagged next mornings, and of the other mornings.
    public var taggedMean: Double
    public var otherMean: Double
    /// `(taggedMean − otherMean) / otherMean`: −0.14 for « 14 % plus bas ».
    public var relativeChange: Double
    /// The gap relative to the usual variability (standard deviation of the other mornings): the effect size.
    public var effectSize: Double
    /// The standard error of the gap between the two means (Welch: `√(s²ₜ/nₜ + s²ₒ/nₒ)`): how much the gap would move by the
    /// chance of the draw alone, larger when next mornings are few or scattered. 0 when nothing varies.
    public var standardError: Double
    /// The number of tagged next mornings and of other mornings where this measurement exists.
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

    /// True when the gap is clear: it exceeds half the usual variability (it matters) and at least two standard errors (it is not
    /// due to the chance of a few mornings). Otherwise « peu d'effet ».
    public var isNotable: Bool {
        abs(effectSize) >= TagImpactAnalyzer.notableEffectSize
            && abs(taggedMean - otherMean) >= TagImpactAnalyzer.notableStandardErrors * standardError
    }

    /// True when the gap goes the wrong way (lower HRV, score or sleep, higher resting heart rate).
    public var isUnfavorable: Bool { metric.higherIsBetter ? taggedMean < otherMean : taggedMean > otherMean }
}

/// Which mornings a tag is compared with.
public enum ImpactComparison: Sendable, Equatable {
    /// The next mornings of evenings logged in the journal without this tag (« Rien de particulier » included): the reference
    /// group when it has at least `TagImpactAnalyzer.minimumCount` mornings.
    case loggedEvenings
    /// All the other measured mornings, journal filled or not: the fallback while there are too few logged evenings.
    case allMornings
}

/// What a tag changes, on average, the next morning. Without enough evenings on both sides, `effects` is empty.
public struct TagImpact: Sendable, Equatable, Identifiable {
    public var factor: ImpactFactor
    /// The tagged evenings followed by a measured morning, and the comparison mornings.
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

    /// The clear gaps, strongest first.
    public var notableEffects: [TagImpactEffect] {
        effects.filter(\.isNotable).sorted { abs($0.effectSize) > abs($1.effectSize) }
    }

    /// The strongest gap, clear or not: what sums up the tag.
    public var strongestEffect: TagImpactEffect? {
        effects.max { abs($0.effectSize) < abs($1.effectSize) }
    }
}

/// Links what marks evenings (entered or detected tags) to the next day's measurements, without deducing anything: a mean,
/// its number of occurrences, and only beyond a minimum. Estimated mornings (check-in without a watch) do not count.
/// The comparison is made with the next mornings of evenings logged without this tag; while there are fewer than the minimum,
/// with all the other measured mornings (issue #143).
public enum TagImpactAnalyzer {
    /// At least this number of tagged next mornings, and of comparison mornings, is needed to compare. 10 and not 5 (#200):
    /// with 5 mornings, chance alone crossed the threshold on one of the four measurements more than once in two. Below it, the
    /// screen says « pas encore assez de soirées ».
    public static let minimumCount = 10
    /// The period read, in days.
    public static let windowDays = 90
    /// Beyond half the usual variability, the gap is called clear, if it also exceeds `notableStandardErrors` standard errors.
    public static let notableEffectSize = 0.5
    /// The gap must be worth at least two standard errors (#200). On a large sample, that is roughly the usual 5% threshold for
    /// one measurement; at 10 next mornings, chance alone crosses it rather 7 to 8 times in 100, and even more often on one of
    /// the four measurements. The two conditions add up, the most cautious choice: a gap is called clear only if it is both large
    /// enough and certain enough.
    public static let notableStandardErrors = 2.0
    /// The effect size given when the comparison mornings do not vary at all.
    static let saturatedEffectSize = 99.0

    /// One result per factor present at least once, the most marked first, then those without enough data (the most advanced
    /// first).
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

    /// The results of the factors present on the evening `evening` that have at least one clear gap, most marked first:
    /// what the « Pourquoi » screen says about yesterday evening (issue #145).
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
            // All other mornings identical: the slightest difference is clear.
            effectSize = taggedMean == otherMean ? 0 : (taggedMean > otherMean ? saturatedEffectSize : -saturatedEffectSize)
        }
        return TagImpactEffect(metric: metric, taggedMean: taggedMean, otherMean: otherMean,
                               relativeChange: (taggedMean - otherMean) / otherMean, effectSize: effectSize,
                               standardError: standardError, taggedCount: taggedValues.count, otherCount: otherValues.count)
    }

    private static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }

    /// The sample standard deviation (n − 1).
    private static func standardDeviation(_ values: [Double], mean: Double) -> Double {
        guard values.count > 1 else { return 0 }
        let squares = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return (squares / Double(values.count - 1)).squareRoot()
    }
}
