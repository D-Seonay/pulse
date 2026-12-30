import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The texts for routines and their exercises, for a session correction and for an import's period.
extension TrainText {
    // MARK: - Routines

    /// « 5 exercices · ~ 65 min · lundi, jeudi »; « Sortie facile · 45 min · hors semaine type » for a run.
    static func routineSubtitle(_ routine: RoutineSummary) -> String {
        var parts: [String] = []
        if routine.day.kind == .run {
            parts.append(runSummary(routine.day))
        } else {
            parts.append(routine.day.isMixed ? steps(routine.exerciseCount) : exercises(routine.exerciseCount))
            parts.append(String(localized: "~ \(routine.estimatedMinutes) min", bundle: .module))
        }
        parts.append(days(of: routine))
        return parts.joined(separator: " · ")
    }

    /// « 5 exercices, environ 1 heure 5 minutes, lundi, jeudi »: the same line without « ~ » or « · », with durations in words.
    static func routineSubtitleSpoken(_ routine: RoutineSummary) -> String {
        var parts: [String] = []
        if routine.day.kind == .run {
            parts.append(runSummarySpoken(routine.day))
        } else {
            parts.append(routine.day.isMixed ? steps(routine.exerciseCount) : exercises(routine.exerciseCount))
            parts.append(approximateMinutes(routine.estimatedMinutes))
        }
        parts.append(days(of: routine))
        return parts.joined(separator: ", ")
    }

    /// « Sortie facile · 40 min »: the type and goal of a run, without its days. A run named after its type (those from the
    /// editor) does not repeat it under its title: « 40 min », or « Course » without a goal.
    /// A guided intervals run gives its blocks in place of the goal: « 10 min + 6 × 400 m, récup 1 min 30 + 10 min ».
    static func runSummary(_ day: RoutineDay) -> String {
        runParts(day, goal: runTarget(day)).joined(separator: " · ")
    }

    /// « Sortie facile, 40 minutes »: `runSummary` spoken in words.
    static func runSummarySpoken(_ day: RoutineDay) -> String {
        runParts(day, goal: runTarget(day, spoken: true)).joined(separator: ", ")
    }

    /// « Sortie longue · 60 min »: a run in the week menu, where two outings of the same type are told apart by their goal or
    /// their blocks.
    static func runMenuTitle(_ day: RoutineDay) -> String {
        ([day.name] + [runTarget(day)].compactMap { $0 }).joined(separator: " · ")
    }

    /// The blocks of a guided intervals run, otherwise the goal; `nil` with neither.
    private static func runTarget(_ day: RoutineDay, spoken: Bool = false) -> String? {
        if day.runType == .intervals, let intervals = day.runIntervals {
            return spoken ? PulseIntervalText.summarySpoken(intervals) : PulseIntervalText.summary(intervals)
        }
        let goal = RunDayEditor.goal(of: day)
        return spoken ? runGoalSpoken(goal) : runGoalValue(goal)
    }

    /// « 45 min », « 7,5 km »; `nil` without a goal.
    static func runGoalValue(_ goal: RunGoal) -> String? {
        switch goal {
        case .none:
            return nil
        case .minutes(let minutes):
            return String(localized: "\(minutes) min", bundle: .module)
        case .kilometres(let kilometres):
            return PulseUnits.current.distance(kilometres: kilometres, maxFractionDigits: 1, grouped: true)
        }
    }

    /// « 45 minutes », « 7,5 kilomètres »; `nil` without a goal.
    static func runGoalSpoken(_ goal: RunGoal) -> String? {
        switch goal {
        case .none: nil
        case .minutes(let minutes): PulseSpoken.duration(seconds: minutes * 60)
        case .kilometres(let kilometres): PulseSpoken.kilometres(kilometres)
        }
    }

    /// « environ 55 minutes », « environ 1 heure 5 minutes »: the estimated duration of a session.
    static func approximateMinutes(_ minutes: Int) -> String {
        String(localized: "environ \(PulseSpoken.duration(seconds: minutes * 60))", bundle: .module)
    }

    /// « 5 exercices · ~ 55 min »: the summary of a routine editor.
    static func editorSummary(exerciseCount: Int, estimatedMinutes: Int) -> String {
        [exercises(exerciseCount), String(localized: "~ \(estimatedMinutes) min", bundle: .module)].joined(separator: " · ")
    }

    /// « 5 exercices, environ 55 minutes ».
    static func editorSummarySpoken(exerciseCount: Int, estimatedMinutes: Int) -> String {
        [exercises(exerciseCount), approximateMinutes(estimatedMinutes)].joined(separator: ", ")
    }

    /// « 16 étapes · ~ 80 min »: a mixed day in the routine editor.
    static func mixedEditorSummary(stepCount: Int, estimatedMinutes: Int) -> String {
        [steps(stepCount), String(localized: "~ \(estimatedMinutes) min", bundle: .module)].joined(separator: " · ")
    }

    /// « 16 étapes, environ 1 heure 20 minutes ».
    static func mixedEditorSummarySpoken(stepCount: Int, estimatedMinutes: Int) -> String {
        [steps(stepCount), approximateMinutes(estimatedMinutes)].joined(separator: ", ")
    }

    /// « 4 routines · 3 séances par semaine »: a program's summary.
    static func programSummary(routineCount: Int, sessionsPerWeek: Int) -> String {
        [routines(routineCount), String(localized: "\(sessions(sessionsPerWeek)) par semaine", bundle: .module)]
            .joined(separator: " · ")
    }

    /// « 4 routines, 3 séances par semaine ».
    static func programSummarySpoken(routineCount: Int, sessionsPerWeek: Int) -> String {
        [routines(routineCount), String(localized: "\(sessions(sessionsPerWeek)) par semaine", bundle: .module)]
            .joined(separator: ", ")
    }

    // MARK: - Routine exercise

    /// « 3 × 8–12 · RPE 8 · repos 2 min »; « Par série · 4–12 · … » with a range per set; « 30–60 s » for a held exercise.
    static func routineExerciseSummary(_ exercise: RoutineExercise, tracksDuration: Bool) -> String {
        let volume = routineExerciseVolume(exercise, tracksDuration: tracksDuration)
        let rpe = PulseFormat.decimal(exercise.targetRPE, maxFractionDigits: 1)
        let rest = PulseFormat.restDuration(seconds: exercise.restSeconds)
        return String(localized: "\(volume) · RPE \(rpe) · repos \(rest)", bundle: .module)
    }

    /// « 3 × 8–12 »: the sets and the range of an exercise, without its effort nor its rest; « Par série · 4–12 » with a range
    /// per set; « 3 × 30–60 s » for a held exercise.
    static func routineExerciseVolume(_ exercise: RoutineExercise, tracksDuration: Bool) -> String {
        let range = tracksDuration ? SetDurationText.range(min: exercise.repsMin, max: exercise.repsMax)
            : "\(exercise.repsMin)\u{2013}\(exercise.repsMax)"
        return exercise.setTargets == nil
            ? String(localized: "\(exercise.sets) × \(range)", bundle: .module)
            : String(localized: "Par série · \(range)", bundle: .module)
    }

    /// « 3 séries de 8 à 12 répétitions, RPE 8, repos 2 minutes »; « par série, de 4 à 12 répétitions, … » with a range per
    /// set; « 3 séries de 30 à 60 secondes, … » for a held exercise.
    static func routineExerciseSpoken(_ exercise: RoutineExercise, tracksDuration: Bool) -> String {
        let volume = routineExerciseVolumeSpoken(exercise, tracksDuration: tracksDuration)
        let rpe = String(localized: "RPE \(PulseFormat.decimal(exercise.targetRPE, maxFractionDigits: 1))", bundle: .module)
        let rest = String(localized: "repos \(PulseSpoken.duration(seconds: exercise.restSeconds))", bundle: .module)
        return [volume, rpe, rest].joined(separator: ", ")
    }

    /// « 3 séries de 8 à 12 répétitions »: `routineExerciseVolume` in words; « par série, de 4 à 12 répétitions » with a range
    /// per set.
    static func routineExerciseVolumeSpoken(_ exercise: RoutineExercise, tracksDuration: Bool) -> String {
        let range = spokenRange(min: exercise.repsMin, max: exercise.repsMax, tracksDuration: tracksDuration)
        return exercise.setTargets == nil
            ? String(localized: "\(sets(exercise.sets)) de \(range)", bundle: .module)
            : String(localized: "par série, de \(range)", bundle: .module)
    }

    /// The header of a collapsed exercise: « Développé couché, 3 séries de 8 à 12 répétitions, RPE 8, repos 2 minutes »,
    /// followed by « à corriger » when its settings have an error.
    /// `supersetLabel`: « A2 » when the exercise is in a superset, spoken « super set A2 ».
    static func routineExerciseLabel(name: String, exercise: RoutineExercise, tracksDuration: Bool, hasIssue: Bool,
                                     supersetLabel: String? = nil) -> String {
        var label = String(localized: "\(name), \(routineExerciseSpoken(exercise, tracksDuration: tracksDuration))", bundle: .module)
        if let supersetLabel { label = String(localized: "\(label), super set \(supersetLabel)", bundle: .module) }
        return hasIssue ? String(localized: "\(label), à corriger", bundle: .module) : label
    }

    /// « 8 à 12 répétitions », « 8 répétitions » when the minimum equals the maximum; in seconds for a held exercise.
    static func spokenRange(min: Int, max: Int, tracksDuration: Bool) -> String {
        if tracksDuration, SetDurationText.isInMinutes(min), SetDurationText.isInMinutes(max) {
            return spokenValues(min: min / 60, max: max / 60, unit: minutesUnit(max / 60))
        }
        return spokenValues(min: min, max: max, unit: tracksDuration ? secondsUnit(max) : repetitionsUnit(max))
    }

    private static func spokenValues(min: Int, max: Int, unit: String) -> String {
        min == max
            ? String(localized: "\(max) \(unit)", bundle: .module)
            : String(localized: "\(min) à \(max) \(unit)", bundle: .module)
    }

    /// The name of a bound's stepper: « Répétitions minimum », « Durée maximale, série 2 ». `setNumber` is `nil` when the
    /// range is shared by all sets.
    static func rangeStepperLabel(isMaximum: Bool, tracksDuration: Bool, setNumber: Int?) -> String {
        let base: String
        switch (tracksDuration, isMaximum) {
        case (false, false): base = String(localized: "Répétitions minimum", bundle: .module)
        case (false, true): base = String(localized: "Répétitions maximum", bundle: .module)
        case (true, false): base = String(localized: "Durée minimale", bundle: .module)
        case (true, true): base = String(localized: "Durée maximale", bundle: .module)
        }
        guard let setNumber else { return base }
        return String(localized: "\(base), série \(setNumber)", bundle: .module)
    }

    /// A bound's value: « 8 répétitions », « 45 secondes ».
    static func rangeStepperValue(_ value: Int, tracksDuration: Bool) -> String {
        tracksDuration ? PulseSpoken.duration(seconds: value) : PulseSpoken.repetitions(value)
    }

    // MARK: - Session correction

    /// What a correction field measures.
    enum CorrectionField {
        case weight
        case reps
        case duration
        case distance
    }

    /// « Charge de la série 2, en kilos » (« en livres » in pounds), « Répétitions de la série 2 », « Durée de la série 2, en
    /// secondes ».
    static func correctionFieldLabel(_ field: CorrectionField, setNumber: Int, units: PulseUnits = .current) -> String {
        switch field {
        case .weight:
            String(localized: "Charge de la série \(setNumber), en \(PulseSpoken.weightUnitName(units: units))", bundle: .module)
        case .reps: String(localized: "Répétitions de la série \(setNumber)", bundle: .module)
        case .duration: String(localized: "Durée de la série \(setNumber), en secondes", bundle: .module)
        case .distance:
            if units.distanceUnit == .km {
                String(localized: "Distance de la série \(setNumber), en kilomètres", bundle: .module)
            } else {
                String(localized: "Distance de la série \(setNumber), en miles", bundle: .module)
            }
        }
    }

    /// « Mon programme, 4 routines, 3 séances par semaine »: a list row whose detail is spoken in words.
    static func rowSpoken(title: String, detail: String) -> String {
        String(localized: "\(title), \(detail)", bundle: .module)
    }

    /// « Squat, Squat, barre »: an exercise alternative, without « · ».
    static func alternativeSpoken(name: String, pattern: String, equipment: String) -> String {
        String(localized: "\(name), \(pattern), \(equipmentInLine(equipment))", bundle: .module)
    }

    // MARK: - Internal

    private static func repetitionsUnit(_ count: Int) -> String {
        PulseLocale.takesSingular(Double(count))
            ? String(localized: "répétition", bundle: .module) : String(localized: "répétitions", bundle: .module)
    }

    private static func minutesUnit(_ count: Int) -> String {
        PulseLocale.takesSingular(Double(count))
            ? String(localized: "minute", bundle: .module) : String(localized: "minutes", bundle: .module)
    }

    private static func secondsUnit(_ count: Int) -> String {
        PulseLocale.takesSingular(Double(count))
            ? String(localized: "seconde", bundle: .module) : String(localized: "secondes", bundle: .module)
    }

    /// The type then the goal of a run; the type is omitted when the day already carries its name, and « Course » stands in as
    /// the summary when nothing is left.
    private static func runParts(_ day: RoutineDay, goal: String?) -> [String] {
        let fallback = String(localized: "Course", bundle: .module)
        let type = day.runType?.localizedName ?? fallback
        let parts = (type == day.name ? [] : [type]) + [goal].compactMap { $0 }
        return parts.isEmpty ? [fallback] : parts
    }

    /// « lundi, jeudi »; « hors semaine type » for a routine that no day schedules.
    private static func days(of routine: RoutineSummary) -> String {
        guard !routine.weekdays.isEmpty else { return String(localized: "hors semaine type", bundle: .module) }
        return routine.weekdays.map(\.trainName).joined(separator: ", ")
    }
}
