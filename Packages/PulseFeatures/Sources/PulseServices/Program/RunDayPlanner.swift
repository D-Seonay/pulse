import Foundation
import PulseDomain

/// Places in the template week the runs that onboarding offers (« 2 séances de musculation et 1 sortie »), so that the
/// adopted program really contains them. Everything is pure: the same week and the same request give the same result.
/// A run never takes the place of a strength session: with no free day, it is not placed.
public enum RunDayPlanner {
    /// A run to place: its day (0 = Monday) and its type.
    public struct Placement: Sendable, Equatable {
        public var weekdayIndex: Int
        public var type: RunType

        public init(weekdayIndex: Int, type: RunType) {
            self.weekdayIndex = weekdayIndex
            self.type = type
        }
    }

    /// The runs the slider asks for: the days that strength, `round(jours × (1 − focus))`, does not take.
    public static func requestedRuns(focus: Double, daysPerWeek: Int) -> Int {
        let days = max(0, daysPerWeek)
        let strength = min(days, max(0, Int((Double(days) * (1 - focus)).rounded())))
        return days - strength
    }

    /// Where to place up to `count` more runs in `week` (Monday to Sunday, `nil` for a rest day).
    ///
    /// - Only on a free day that is not a mandatory rest. When there are fewer free days than runs, the extra runs are not
    ///   placed: no session gives up its place.
    /// - Among the free days, first those that do not follow a heavy legs session (`HeavyLegs`, like the anti-interference
    ///   rule); failing that, those that follow a lighter legs session; the day after the heaviest only if it is the only
    ///   one left. The week repeats: Monday follows Sunday.
    /// - With two or more runs in the week, only one is long, as late as possible in the week, and only on a day that does
    ///   not follow heavy legs: the anti-interference rule would otherwise move it every week. The others are easy, as far
    ///   as possible from the runs already there, then from strength sessions: the week stays spread out. A single run is
    ///   easy.
    public static func placements(adding count: Int, to week: [RoutineDay?], restWeekdays: [Weekday],
                                  directory: ExerciseDirectory) -> [Placement] {
        var draft = Draft(week: week, restWeekdays: restWeekdays, directory: directory)
        let placeable = min(count, draft.freeCount)
        guard placeable > 0 else { return [] }
        var placements: [Placement] = []
        if draft.runCount + placeable >= 2, !draft.hasLongRun, let index = draft.longRunDay() {
            draft.markRun(at: index)
            placements.append(Placement(weekdayIndex: index, type: .long))
        }
        while placements.count < placeable, let index = draft.easyRunDay() {
            draft.markRun(at: index)
            placements.append(Placement(weekdayIndex: index, type: .easy))
        }
        return placements
    }

    /// The program with the runs it lacks to count `runs`, as long as its week does not exceed `sessions` sessions: it gets
    /// `min(runs − celles qu'il a déjà, sessions − ses séances)`, never less than zero. The program's runs count and are
    /// never removed; a program that already exceeds `sessions` stays as is.
    /// The easy runs added share one run day (the program's if it has one), like a routine placed twice in the week.
    public static func adding(runs: Int, upTo sessions: Int, to program: Program, restWeekdays: [Weekday],
                              directory: ExerciseDirectory) -> Program {
        let count = Weekday.allCases.count
        let layout = Array((program.weekLayout + [UUID?](repeating: nil, count: count)).prefix(count))
        let week = layout.map { id in id.flatMap { id in program.days.first { $0.id == id } } }
        let placed = week.compactMap { $0 }
        let missing = min(runs - placed.filter { $0.kind == .run }.count, sessions - placed.count)
        let placements = placements(adding: missing, to: week, restWeekdays: restWeekdays, directory: directory)
        guard !placements.isEmpty else { return program }
        var result = program
        result.weekLayout = layout
        var easyID = program.days.sorted { $0.order < $1.order }.first { $0.kind == .run && $0.runType == .easy }?.id
        for placement in placements {
            let dayID: UUID
            if placement.type == .easy, let easyID {
                dayID = easyID
            } else {
                let day = RunDayEditor.make(type: placement.type, order: result.days.count)
                result.days.append(day)
                dayID = day.id
                if placement.type == .easy { easyID = day.id }
            }
            result.weekLayout[placement.weekdayIndex] = dayID
        }
        for index in result.days.indices { result.days[index].order = index }
        result.sessionsPerWeek = result.weekLayout.compactMap { $0 }.count
        return result
    }
}

/// The week being filled in: what each day carries, and what weighs on the next day.
private struct Draft {
    private enum Slot {
        case free
        /// A mandatory rest: nothing is placed there.
        case rest
        /// A strength session: nothing is placed there, and a run keeps away from it when it has the choice.
        case strength
        case run
    }

    private var slots: [Slot]
    /// What a run costs on that day: 0 with no heavy legs the day before, 1 after a heavy legs session, 2 after the
    /// heaviest of the week.
    private let penalties: [Int]
    let hasLongRun: Bool

    init(week: [RoutineDay?], restWeekdays: [Weekday], directory: ExerciseDirectory) {
        let count = Weekday.allCases.count
        let days = Array((week + [RoutineDay?](repeating: nil, count: count)).prefix(count))
        let rest = Set(restWeekdays.map(\.index))
        slots = days.enumerated().map { index, day in
            guard let day else { return rest.contains(index) ? .rest : .free }
            return day.kind == .run ? .run : .strength
        }
        hasLongRun = days.contains { $0?.kind == .run && $0?.runType == .long }
        let legSets = days.map { day -> Int in
            guard let day, HeavyLegs.isHeavy(day, directory: directory) else { return 0 }
            return HeavyLegs.legSets(day, directory: directory)
        }
        let heaviest = legSets.max() ?? 0
        penalties = (0..<count).map { index in
            let before = legSets[(index + count - 1) % count]
            if before == 0 { return 0 }
            return before == heaviest ? 2 : 1
        }
    }

    private var runIndices: [Int] {
        slots.indices.filter { if case .run = slots[$0] { true } else { false } }
    }

    private var strengthIndices: [Int] {
        slots.indices.filter { if case .strength = slots[$0] { true } else { false } }
    }

    private var freeIndices: [Int] {
        slots.indices.filter { if case .free = slots[$0] { true } else { false } }
    }

    var runCount: Int {
        runIndices.count
    }

    var freeCount: Int {
        freeIndices.count
    }

    mutating func markRun(at index: Int) {
        slots[index] = .run
    }

    /// The last free day of the week that does not follow heavy legs; `nil` if there is none.
    func longRunDay() -> Int? {
        freeIndices.last { penalties[$0] == 0 }
    }

    /// The free day least exposed to heavy legs, then the farthest from the runs already placed, then the farthest from
    /// strength sessions, then the earliest.
    func easyRunDay() -> Int? {
        let free = freeIndices
        guard let lowest = free.map({ penalties[$0] }).min() else { return nil }
        let runs = runIndices
        let strength = strengthIndices
        return free.filter { penalties[$0] == lowest }.max { lhs, rhs in
            let left = (distance(from: lhs, to: runs), distance(from: lhs, to: strength))
            let right = (distance(from: rhs, to: runs), distance(from: rhs, to: strength))
            // With equal distances, the earliest day wins.
            return left != right ? left < right : lhs > rhs
        }
    }

    /// The distance to the nearest of `others`, the week repeating; with none, the day is as far as can be.
    private func distance(from index: Int, to others: [Int]) -> Int {
        others.map { circularDistance($0, index) }.min() ?? Int.max
    }

    private func circularDistance(_ first: Int, _ second: Int) -> Int {
        let gap = abs(first - second)
        return min(gap, slots.count - gap)
    }
}
