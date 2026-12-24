import Foundation
import PulseDomain

/// A suggested drop in an exercise's loads: after a layoff, on a plateau, or after two sessions in a row below the range.
public struct LoadDrop: Sendable, Equatable, Codable {
    public enum Reason: Sendable, Equatable, Codable {
        /// A return after `weeks` full weeks without the exercise.
        case layoff(weeks: Int)
        /// Two sessions in a row where the bottom of the range was not reached.
        case misses
        /// A plateau (`PlateauDetector`, in PulseServices): the best estimated 1RM is no longer exceeded.
        case plateau
        /// The first session of the exercise after recovery from a pain that had kept it out (#245).
        case painReturn
        /// The first session of the exercise after a training break taken for illness (`TrainingBreak`).
        case illnessReturn
    }

    public var reason: Reason
    /// The drop in percent: 15 for −15%.
    public var percent: Int

    public init(reason: Reason, percent: Int) {
        self.reason = reason
        self.percent = percent
    }

    /// The factor of the loads: 0.85 for −15%.
    public var factor: Double { 1 - Double(percent) / 100 }

    /// « Reprise après 6 semaines : −5 % », « Plateau : on repart un peu plus léger, −10 % », « Deux séances sous la
    /// fourchette : −5 % ». A break of 29 to 34 days, four full weeks but beyond the rule, reads « Reprise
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

/// When and by how much to lower an exercise's suggested loads. Pure: the history is read before the call.
///
/// **Layoff** (issue #149, Overload scale `SPEC.md` §7.10). The break is counted in calendar days (`calendarDays`)
/// since the last session with the exercise (deload included):
///
/// | Break                    | Drop |
/// |--------------------------|--------|
/// | 4 weeks (28 days) or less | none |
/// | more than 4, up to 8 wks | −5%   |
/// | more than 8, up to 12 wks | −10% |
/// | more than 12, up to 16 wks | −15% |
/// | more than 16 weeks       | −20%  |
///
/// Maximal strength stays almost intact for about four weeks of rest, then declines with the length of the rest
/// (Bosquet et al. 2013); double progression climbs back quickly.
///
/// **Plateau.** When `PlateauDetector` (PulseServices) sees a plateau on the exercise, its loads drop by 10% and the
/// reps restart from the bottom of the range: a deload of that exercise alone, heuristic (Bell et al. 2023, no validated
/// value). The detector already skips sessions in fatigue or deload, and restarts from the session that received this drop.
///
/// **Repeated misses.** A session « sous la fourchette » has at least one working or to-failure set (no warmup, no
/// drop set, no set without reps entered) below its own target: the reps suggested that day, or the bottom of the
/// range of its set in today's routine if it is lower. A squat done as 5 × 5 therefore does not fail when the day's
/// range is 8–12 (exercise added during the session, program change). A set without suggested reps (imported, held
/// exercise) does not state its target: it is not counted. Two sessions in a row like that, outside deload: −5%,
/// or −10% when more than half of the counted sets missed both times.
/// **Return after pain** (#245). The first time an exercise ruled out by pain comes back, after recovery:
/// −10%, like a plateau, while checking that the area holds. Heuristic, no validated value.
///
/// A layoff takes precedence over the plateau, which takes precedence over repeated misses: the sessions before the break
/// say little now, and the plateau drop covers the misses one. A break of more than four weeks keeps its own drop,
/// the return after pain comes right after.
public enum LoadDropRule {
    /// Beyond four weeks without the exercise (29 days and more), the session is a layoff.
    public static let layoffDays = 29
    static let missPercent = 5
    static let heavyMissPercent = 10
    static let plateauPercent = 10
    static let painReturnPercent = 10
    /// The first session of an exercise after an illness break: −10 %, like a pain return, while the body gets back up to speed.
    /// A heuristic, without a validated value.
    static let illnessReturnPercent = 10

    /// The calendar days from `start` to `end`, midnight to midnight in `calendar`: Monday at 19:00 then two Mondays later at
    /// 18:30 make 14 days. The break in suggested loads and the plateau restart are both counted this way.
    public static func calendarDays(from start: Date, to end: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }

    /// The drop of a layoff after `days` days without the exercise, `nil` up to four weeks.
    public static func layoffPercent(daysSinceLast days: Int) -> Int? {
        switch days {
        case ..<layoffDays: nil
        case ...56: 5
        case ...84: 10
        case ...112: 15
        default: 20
        }
    }

    /// The day's drop, or `nil`. `daysSinceLast`: the days since the last session with the exercise; `recentSets`: the
    /// non-warmup sets of its latest non-deload sessions, from most recent to oldest; `plateau`: a plateau is detected on
    /// the exercise; `painReturn`: the exercise comes back after recovery from a pain that had kept it out.
    /// `illnessReturn`: the exercise comes back for the first time after an illness break; it comes right after a layoff.
    /// For a held exercise, the range is read in seconds.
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

    /// The counted sets of a session and those under their target: the reps suggested that day, or the bottom of the range of
    /// set *n* of the routine if it is lower. Without a recorded target, the set is not counted. A held exercise does not
    /// record its planned duration: none of its sets count.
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

    /// A drop of more than twice the wanted one is not suggested: 4 kg → 2 kg would make −50% for a −5% rule.
    static let maximumCutRatio = 2.0

    /// `weightKg` lowered by `factor`, rounded to the nearest feasible load, and at least one step lower. Unchanged when
    /// nothing goes lower: the bar alone, a zero load, the machine's smallest load (never 0 kg), or a step
    /// of more than twice the wanted drop (a small dumbbell in 2 kg steps).
    public static func lower(_ weightKg: Double, factor: Double, incrementKg: Double, rounding: WeightRounding) -> Double {
        let nearest = PlateRounding.nearestLoad(weightKg * factor, increment: incrementKg, rounding: rounding)
        let candidate = nearest < weightKg ? nearest
            : PlateRounding.floorLoad(weightKg - max(incrementKg, 0.01), increment: incrementKg, rounding: rounding)
        let intendedCut = weightKg * (1 - factor)
        guard candidate < weightKg, candidate >= smallestLoad(incrementKg: incrementKg, rounding: rounding),
              weightKg - candidate <= maximumCutRatio * intendedCut + 1e-9 else { return weightKg }
        return candidate
    }

    /// The smallest load that can be set: the bar alone, otherwise one step; never 0 kg.
    private static func smallestLoad(incrementKg: Double, rounding: WeightRounding) -> Double {
        if case .plates(let barKg, _) = rounding, barKg > 0 { return barKg }
        return max(incrementKg, 0.01)
    }

    // swiftlint:disable function_parameter_count
    /// The sets suggested after the drop: set *n* restarts from the load of set *n* of last time (the last set as a
    /// fallback), lowered, at the bottom of its range, with no increase. A set without a reference load keeps its
    /// suggestion. `nil` when no load goes down: the drop is then not announced.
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
