import Foundation

/// Reads the parsed JSON of a version 1 link into a `SharedProgram`.
///
/// It follows `site/src/lib/shared-program/program.ts` function for function: the two readers must refuse and accept the
/// same links (the fixtures of the site are the reference). Where the site only checks a value, this reader keeps it.
enum SharedProgramParser {
    /// A value of the wrong type or a limit exceeded. Never leaves `SharedProgramLink.read`.
    struct Unreadable: Error {}

    private static let daysInAWeek = 7
    /// A row holds at least the exercise, the sets, the two bounds, the effort and the rest.
    private static let requiredRowValues = 6
    /// 2^53 − 1: beyond it, a JSON number is no longer a whole number the site can tell from its neighbors.
    private static let largestWholeNumber = 9_007_199_254_740_991.0

    static func program(from json: Any) throws -> SharedProgram {
        let content = try object(json)
        let entries = try optional(content["c"]) { try list($0, longest: SharedProgramLimits.customExercises) } ?? []
        let customExercises = try entries.map(customExercise)
        let days = try list(content["d"], longest: SharedProgramLimits.days).map(day)
        let week = try list(content["w"], longest: daysInAWeek)
        guard !days.isEmpty, week.count == daysInAWeek else { throw Unreadable() }
        return SharedProgram(name: try name(content["n"]), week: try week.map { try weekEntry($0, dayCount: days.count) },
                             days: days, customExercises: customExercises)
    }

    // MARK: - Days

    private static func weekEntry(_ value: Any, dayCount: Int) throws -> Int? {
        guard let index = try optional(value, integer), index >= 0, index < dayCount else { return nil }
        return index
    }

    private static func day(_ value: Any) throws -> SharedProgramDay {
        let entry = try object(value)
        let dayName = try name(entry["n"])
        // Both keys are checked even though the exercises win: a value of the wrong type refuses the link wherever it is.
        let rows = try optional(entry["x"]) { try list($0, longest: SharedProgramLimits.exercisesPerDay) }
        let planned = try optional(entry["r"], run)
        if let rows { return SharedProgramDay(name: dayName, content: .strength(try rows.map(exercise))) }
        if let planned { return SharedProgramDay(name: dayName, content: .run(planned)) }
        throw Unreadable()
    }

    private static func exercise(_ value: Any) throws -> SharedProgramExercise {
        let row = try list(value, longest: .max)
        guard row.count >= requiredRowValues else { throw Unreadable() }
        let reference: SharedProgramExercise.Reference = if let identifier = row[0] as? String {
            .catalog(identifier)
        } else {
            .custom(try integer(row[0]))
        }
        let setTargets = try optional(row.count > 7 ? row[7] : nil) { pairs in
            try list(pairs, longest: SharedProgramLimits.setTargets).map(setTarget)
        }
        return SharedProgramExercise(
            reference: reference, sets: try integer(row[1]), repsMin: try integer(row[2]), repsMax: try integer(row[3]),
            targetRPE: try number(row[4]), restSeconds: try integer(row[5]),
            supersetGroup: try optional(row.count > 6 ? row[6] : nil, integer), setTargets: setTargets)
    }

    private static func setTarget(_ value: Any) throws -> SetTarget {
        let pair = try list(value, longest: 2)
        guard pair.count == 2 else { throw Unreadable() }
        return SetTarget(repsMin: try integer(pair[0]), repsMax: try integer(pair[1]))
    }

    private static func run(_ value: Any?) throws -> SharedProgramRun {
        let planned = try object(value)
        return SharedProgramRun(type: try optional(planned["y"], text) ?? "", minutes: try optional(planned["m"], integer),
                                kilometers: try optional(planned["km"], number), intervals: try optional(planned["i"], intervals) ?? nil)
    }

    /// Nil when the link does not give enough to describe the intervals: the run is kept without them.
    private static func intervals(_ value: Any?) throws -> IntervalWorkout? {
        let guided = try object(value)
        let warmupMinutes = try optional(guided["wu"], integer)
        let repetitions = try optional(guided["n"], integer)
        let seconds = try optional(guided["es"], integer)
        let meters = try optional(guided["em"], integer)
        let recoverySeconds = try optional(guided["rec"], integer)
        let cooldownMinutes = try optional(guided["cd"], integer)
        guard let repetitions else { return nil }
        let effort: IntervalLength
        switch (seconds, meters) {
        case (let seconds?, nil): effort = .seconds(seconds)
        case (nil, let meters?): effort = .meters(meters)
        default: return nil
        }
        return IntervalWorkout(warmupMinutes: warmupMinutes ?? 0, repetitions: repetitions, effort: effort,
                               recoverySeconds: recoverySeconds ?? 0, cooldownMinutes: cooldownMinutes ?? 0)
    }

    // MARK: - Custom exercises

    /// The site reads the name and the unit of a custom exercise, and nothing else: those two refuse the link when they
    /// have the wrong type. The other keys never do. A category this version does not know leaves the place empty.
    private static func customExercise(_ value: Any) throws -> SharedCustomExercise? {
        let entry = try object(value)
        let exerciseName = try name(entry["n"])
        let tracksDuration = try optional(entry["td"], boolean) ?? false
        guard !exerciseName.isEmpty,
              let primaryMuscle = category(Muscle.self, entry["pm"]),
              let equipment = category(Equipment.self, entry["eq"]),
              let pattern = category(MovementPattern.self, entry["pa"]),
              let region = category(BodyRegion.self, entry["rg"]),
              let secondaryMuscles = secondaryMuscles(entry["sm"], primary: primaryMuscle),
              let loadKind = isLeftOut(entry["lk"]) ? LoadKind.external : category(LoadKind.self, entry["lk"])
        else { return nil }
        return SharedCustomExercise(
            name: exerciseName, primaryMuscle: primaryMuscle, secondaryMuscles: secondaryMuscles, equipment: equipment,
            pattern: pattern, region: region, loadKind: loadKind, isUnilateral: (try? boolean(entry["un"])) ?? false,
            isCompound: (try? boolean(entry["co"])) ?? false, tracksDuration: tracksDuration,
            incrementKg: try? number(entry["inc"]), restSeconds: try? integer(entry["rs"]))
    }

    private static func category<Value: RawRepresentable>(_: Value.Type, _ value: Any?) -> Value? where Value.RawValue == String {
        (value as? String).flatMap(Value.init(rawValue:))
    }

    /// Nil when the value is not a list of muscles this version knows.
    private static func secondaryMuscles(_ value: Any?, primary: Muscle) -> [Muscle]? {
        if isLeftOut(value) { return [] }
        guard let names = value as? [Any] else { return nil }
        var muscles: Set<Muscle> = []
        for name in names {
            guard let muscle = category(Muscle.self, name) else { return nil }
            muscles.insert(muscle)
        }
        return Muscle.allCases.filter { $0 != primary && muscles.contains($0) }
    }

    // MARK: - Values

    private static func isLeftOut(_ value: Any?) -> Bool {
        value == nil || value is NSNull
    }

    /// A key that may be left out: missing or `null` reads as nil, anything else must have the right type.
    private static func optional<Value>(_ value: Any?, _ read: (Any?) throws -> Value) throws -> Value? {
        isLeftOut(value) ? nil : try read(value)
    }

    private static func object(_ value: Any?) throws -> [String: Any] {
        guard let object = value as? [String: Any] else { throw Unreadable() }
        return object
    }

    private static func list(_ value: Any?, longest: Int) throws -> [Any] {
        guard let list = value as? [Any], list.count <= longest else { throw Unreadable() }
        return list
    }

    private static func text(_ value: Any?) throws -> String {
        guard let text = value as? String else { throw Unreadable() }
        return text
    }

    private static func name(_ value: Any?) throws -> String {
        SharedProgramLink.cleanName(try optional(value, text) ?? "")
    }

    /// A JSON `true` or `false`. Foundation also reads the numbers 0 and 1 as booleans: they are not.
    private static func boolean(_ value: Any?) throws -> Bool {
        guard let number = value as? NSNumber, isBoolean(number) else { throw Unreadable() }
        return number.boolValue
    }

    /// A JSON number that is finite.
    private static func number(_ value: Any?) throws -> Double {
        guard let number = value as? NSNumber, !isBoolean(number), number.doubleValue.isFinite else { throw Unreadable() }
        return number.doubleValue
    }

    /// A JSON number with a whole value, however it is written (`3`, `3.0`, `3e0`), up to 2^53 − 1 in both directions.
    private static func integer(_ value: Any?) throws -> Int {
        let whole = try number(value)
        guard whole == whole.rounded(), abs(whole) <= largestWholeNumber else { throw Unreadable() }
        return Int(whole)
    }

    private static func isBoolean(_ number: NSNumber) -> Bool {
        CFGetTypeID(number) == CFBooleanGetTypeID()
    }
}
