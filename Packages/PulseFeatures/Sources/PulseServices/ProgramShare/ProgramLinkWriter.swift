import Foundation
import PulseDomain

/// Why a program cannot be shared as a link.
public enum ProgramShareIssue: Error, Sendable, Equatable {
    /// The program has no day yet: there is nothing to share.
    case noDay
    /// The program does not fit in a link another Pulse will read (design of 2026-12-26, §5.3).
    case tooLarge
}

/// Writes the link of a program (design §5 and §6): its days, its exercises, its sets and its rest. Identifiers, the
/// block, loads, history and settings stay on the phone.
public enum ProgramLinkWriter {
    private static let daysInAWeek = 7

    /// What a link says of `program`, as a reader gets it back: names cleaned, days and exercises in their order, the
    /// custom exercises the program uses listed once each in the order it first uses them (archived ones included).
    /// A row whose custom exercise is not in `userExercises`, or has no name that can be shown, is left out.
    public static func content(of program: Program, userExercises: [UserExercise]) -> SharedProgram {
        let days = inOrder(program.days, by: \.order)
        let positions = Dictionary(days.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        var customExercises = CustomExercises(userExercises)
        let written = days.map { day in
            SharedProgramDay(name: SharedProgramLink.cleanName(day.name), content: content(of: day, customExercises: &customExercises))
        }
        let week = (0..<daysInAWeek).map { weekday in
            program.weekLayout.indices.contains(weekday) ? program.weekLayout[weekday].flatMap { positions[$0] } : nil
        }
        return SharedProgram(name: SharedProgramLink.cleanName(program.name), week: week, days: written,
                             customExercises: customExercises.listed)
    }

    /// The address to share: the page of the site in French or in English, with the program after `#`.
    /// `.tooLarge` when the address passes 8,000 characters or when a reader would refuse the link.
    public static func address(of program: Program, userExercises: [UserExercise], french: Bool) -> Result<String, ProgramShareIssue> {
        guard !program.days.isEmpty else { return .failure(.noDay) }
        guard let fragment = SharedProgramLink.fragment(for: content(of: program, userExercises: userExercises)) else {
            return .failure(.tooLarge)
        }
        let address = SharedProgramAddress.webAddress(fragment: fragment, french: french)
        // Reading the link back applies every limit of a reader at once: days, exercises a day, custom exercises, ranges
        // per set and the size of the JSON.
        guard address.count <= SharedProgramLimits.addressLength, case .program = SharedProgramLink.read(fragment: fragment) else {
            return .failure(.tooLarge)
        }
        return .success(address)
    }

    // MARK: - Days

    private static func content(of day: RoutineDay, customExercises: inout CustomExercises) -> SharedProgramDay.Content {
        guard day.kind == .strength else { return .run(run(of: day)) }
        return .strength(inOrder(day.exercises, by: \.order).compactMap { exercise in
            let reference: SharedProgramExercise.Reference
            switch exercise.exercise {
            case .content(let id): reference = .catalog(id)
            case .user(let id):
                guard let position = customExercises.position(of: id) else { return nil }
                reference = .custom(position)
            }
            return SharedProgramExercise(reference: reference, sets: exercise.sets, repsMin: exercise.repsMin, repsMax: exercise.repsMax,
                                         targetRPE: exercise.targetRPE, restSeconds: exercise.restSeconds,
                                         supersetGroup: exercise.supersetGroup, setTargets: exercise.setTargets)
        })
    }

    /// A run as the editor reads it (`RunDayEditor.normalized`): its type, easy when none is stored; the blocks of guided
    /// intervals, which have no goal; otherwise one goal, the duration when the day stores both.
    private static func run(of day: RoutineDay) -> SharedProgramRun {
        let type = (day.runType ?? RunDayRules.defaultType).rawValue
        if day.runType == .intervals, let intervals = day.runIntervals {
            return SharedProgramRun(type: type, intervals: intervals)
        }
        switch RunDayEditor.goal(of: day) {
        case .none: return SharedProgramRun(type: type)
        case .minutes(let minutes): return SharedProgramRun(type: type, minutes: minutes)
        case .kilometres(let kilometres): return SharedProgramRun(type: type, kilometers: kilometres)
        }
    }

    /// `elements` by their stored order; two with the same order stay as they are listed.
    private static func inOrder<Element>(_ elements: [Element], by order: KeyPath<Element, Int>) -> [Element] {
        elements.enumerated()
            .sorted { ($0.element[keyPath: order], $0.offset) < ($1.element[keyPath: order], $1.offset) }
            .map(\.element)
    }
}

/// The custom exercises of a link, numbered as the rows meet them.
private struct CustomExercises {
    private let known: [UUID: SharedCustomExercise]
    private var positions: [UUID: Int] = [:]
    private(set) var listed: [SharedCustomExercise?] = []

    init(_ userExercises: [UserExercise]) {
        known = Dictionary(userExercises.compactMap { exercise in Self.shared(exercise).map { (exercise.id, $0) } },
                           uniquingKeysWith: { first, _ in first })
    }

    /// Where the exercise is in the link: it is added the first time a row names it. Nil for one that cannot travel.
    mutating func position(of id: UUID) -> Int? {
        if let position = positions[id] { return position }
        guard let exercise = known[id] else { return nil }
        positions[id] = listed.count
        listed.append(exercise)
        return listed.count - 1
    }

    /// Nil when the name, once cleaned, is empty: a reader would not know what to call the exercise.
    private static func shared(_ exercise: UserExercise) -> SharedCustomExercise? {
        let name = SharedProgramLink.cleanName(exercise.name)
        guard !name.isEmpty else { return nil }
        let secondaryMuscles = Set(exercise.secondaryMuscles)
        return SharedCustomExercise(
            name: name, primaryMuscle: exercise.primaryMuscle,
            secondaryMuscles: Muscle.allCases.filter { $0 != exercise.primaryMuscle && secondaryMuscles.contains($0) },
            equipment: exercise.equipment, pattern: exercise.pattern, region: exercise.region, loadKind: exercise.loadKind,
            isUnilateral: exercise.isUnilateral, isCompound: exercise.isCompound, tracksDuration: exercise.tracksDuration,
            incrementKg: exercise.defaultIncrementKg, restSeconds: exercise.defaultRestSeconds)
    }
}
