import Foundation
import PulseContent
import PulseDomain

/// The number of weighted sets of a muscle.
public struct MuscleLoad: Sendable, Equatable, Identifiable {
    public var muscle: Muscle
    public var sets: Double

    public var id: Muscle { muscle }

    public init(muscle: Muscle, sets: Double) {
        self.muscle = muscle
        self.sets = sets
    }
}

/// A muscle group little worked over the period, with its worked muscles for the sentence « Tronc peu sollicité : … ».
public struct NeglectedGroup: Sendable, Equatable, Identifiable {
    public var group: MuscleGroup
    /// The group's weighted sets, brought down to a week.
    public var weeklySets: Double
    /// The group's muscles that have at least one set, from the most to the least worked.
    public var muscles: [MuscleLoad]

    public var id: MuscleGroup { group }

    public init(group: MuscleGroup, weeklySets: Double, muscles: [MuscleLoad]) {
        self.group = group
        self.weeklySets = weeklySets
        self.muscles = muscles
    }
}

/// The Muscles view: weight per muscle for the heat map, the most worked, the neglected groups and the push / pull and upper /
/// lower balance (spec M7 §8).
public struct MuscleStats: Sendable, Equatable {
    /// Under this mean of weighted sets per week, a group is neglected.
    public static let neglectedWeeklySets = 4.0
    /// The set ratio (push over pull, upper over lower) that stays balanced.
    public static let balanceRange = 0.67...1.5
    /// The « délaissé » rule only applies from this period, in days.
    static let neglectedMinimumDays = 30
    /// Under this much history within the period (calendar days), the weekly mean does not mean anything yet.
    static let neglectedMinimumHistoryDays = 14
    static let topCount = 8

    /// 1 per working set for a primary muscle, 0.5 for a secondary one (like `SessionRecap`).
    public var weights: [Muscle: Double]
    /// The eight muscles with the highest total, on a tie in the order of `Muscle.allCases`.
    public var top: [MuscleLoad]
    /// From the least worked group to the most worked; empty under 30 days or without a strength session each week.
    public var neglected: [NeglectedGroup]
    /// The working sets (unweighted) by movement pattern; the core goes in neither upper nor lower.
    public var push: Int
    public var pull: Int
    public var upper: Int
    public var lower: Int
    public var isPushPullUnbalanced: Bool
    public var isUpperLowerUnbalanced: Bool
    /// The finished strength sessions of the period, whether their exercises resolve or not.
    public var strengthSessions: Int

    private static let pushPatterns: Set<MovementPattern> = [.horizontalPush, .chestFly, .verticalPush, .elbowExtension]
    private static let pullPatterns: Set<MovementPattern> = [.verticalPull, .horizontalPull, .elbowFlexion]

    // swiftlint:disable function_parameter_count
    /// `historyStart`: the end of onboarding or the first session; the weekly mean does not go back before it (`nil`: the whole
    /// period).
    public static func make(sessions: [WorkoutSession], directory: ExerciseDirectory, historyStart: Date?, period: StatsPeriod,
                            now: Date, calendar: Calendar) -> MuscleStats {
        let interval = period.interval(now: now, calendar: calendar)
        let completed = sessions.filter {
            $0.kind == .strength && $0.status == .completed && interval.start <= $0.startedAt && $0.startedAt < interval.end
        }
        let working = completed.flatMap(\.sets).filter { $0.setType != .warmup }
        let weights = SessionRecap.muscleWeights(of: working, directory: directory)

        var push = 0, pull = 0, upper = 0, lower = 0
        for set in working {
            guard let exercise = directory.info(set.exercise) else { continue }
            if pushPatterns.contains(exercise.pattern) { push += 1 }
            if pullPatterns.contains(exercise.pattern) { pull += 1 }
            if exercise.region == .upper { upper += 1 }
            if exercise.region == .lower { lower += 1 }
        }

        return MuscleStats(
            weights: weights, top: Array(ranked(weights).prefix(topCount)),
            neglected: neglected(weights: weights, strengthSessions: completed.count, period: period,
                                 days: clampedDays(of: interval, since: historyStart, calendar: calendar)),
            push: push, pull: pull, upper: upper, lower: lower,
            isPushPullUnbalanced: isUnbalanced(push, pull), isUpperLowerUnbalanced: isUnbalanced(upper, lower),
            strengthSessions: completed.count)
    }
    // swiftlint:enable function_parameter_count

    /// The muscles that have sets, from the most to the least worked; on a tie, the order of `Muscle.allCases`.
    static func ranked(_ weights: [Muscle: Double]) -> [MuscleLoad] {
        Muscle.allCases
            .compactMap { muscle in weights[muscle].map { MuscleLoad(muscle: muscle, sets: $0) } }
            .enumerated()
            .sorted { $0.element.sets != $1.element.sets ? $0.element.sets > $1.element.sets : $0.offset < $1.offset }
            .map(\.element)
    }

    /// The calendar days of the period since the start of the history: the weeks before the first session do not count (without
    /// `historyStart`, the whole period).
    private static func clampedDays(of interval: DateInterval, since historyStart: Date?, calendar: Calendar) -> Int {
        let start = historyStart.map { max(interval.start, calendar.startOfDay(for: $0)) } ?? interval.start
        return calendar.dateComponents([.day], from: start, to: interval.end).day ?? 0
    }

    /// A group under `neglectedWeeklySets`, when the period is at least 30 days long, the history covers at least 14 days of the
    /// period (`days`) and there is one session per week on average. A group without a set counts (it is neglected), hence the walk
    /// over all groups.
    private static func neglected(weights: [Muscle: Double], strengthSessions: Int, period: StatsPeriod, days: Int) -> [NeglectedGroup] {
        let weeks = Double(days) / 7
        guard period.days >= neglectedMinimumDays, days >= neglectedMinimumHistoryDays,
              Double(strengthSessions) / weeks >= 1 else { return [] }
        let groups = MuscleGroup.allCases.map { group -> NeglectedGroup in
            let muscles = ranked(weights).filter { MuscleGroup($0.muscle) == group }
            return NeglectedGroup(group: group, weeklySets: muscles.reduce(0) { $0 + $1.sets } / weeks, muscles: muscles)
        }
        return groups
            .filter { $0.weeklySets < neglectedWeeklySets }
            .enumerated()
            .sorted { $0.element.weeklySets != $1.element.weeklySets
                ? $0.element.weeklySets < $1.element.weeklySets : $0.offset < $1.offset }
            .map(\.element)
    }

    /// Unbalanced when one of the two has sets and the ratio leaves `balanceRange`; the other at zero counts too.
    private static func isUnbalanced(_ first: Int, _ second: Int) -> Bool {
        guard first > 0 || second > 0 else { return false }
        guard first > 0, second > 0 else { return true }
        return !balanceRange.contains(Double(first) / Double(second))
    }
}
