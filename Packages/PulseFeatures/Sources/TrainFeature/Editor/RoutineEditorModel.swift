import Foundation
import Observation
import PulseDomain
import PulseServices

/// What prevents a routine from being saved.
public enum RoutineEditorError: Error, Equatable, Sendable {
    /// An exercise is out of bounds, or the routine has no name.
    case invalid
    /// The program or the routine no longer exists.
    case missing
}

/// The editor of a strength routine (spec M4 §11.2). Changes are made on a draft: nothing is saved
/// before `save()`, which refuses while an exercise is out of bounds. The increment, however, is a setting of the exercise: it is
/// written right away in `ExerciseSettings`. A mixed day can only be renamed: its steps are shown read-only (`mixedSteps`)
/// and saving keeps its circuit and its fallback stations as stored.
@MainActor
@Observable
public final class RoutineEditorModel {
    private static let fallbackIncrementKg = 2.5

    public private(set) var day: RoutineDay
    public private(set) var directory: ExerciseDirectory
    /// True once the routine has been read, whether it was found or not.
    public private(set) var hasLoaded = false
    /// True if the program or the routine cannot be found, or if the routine is not a strength one (editable in M6).
    public private(set) var isMissing = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let environment: TrainEnvironment
    @ObservationIgnored private let programID: UUID
    private var saved: RoutineDay
    private var profile: UserProfile?
    private var settings: [ExerciseReference: ExerciseSettings] = [:]

    public init(environment: TrainEnvironment, programID: UUID, dayID: UUID) {
        self.environment = environment
        self.programID = programID
        let placeholder = RoutineDay(id: dayID, order: 0, name: "", kind: .strength)
        day = placeholder
        saved = placeholder
        directory = ExerciseDirectory(library: environment.library, userExercises: [])
    }

    /// Reads the routine, the user's exercises, the profile and the settings. No effect once the routine has been read: coming back from
    /// the library must not undo the draft. If a read fails, the screen shows an error.
    public func load() async {
        guard !hasLoaded else { return }
        do {
            let program = try await environment.programs.program(id: programID)
            try await refreshReferences()
            if var found = program?.days.first(where: { $0.id == day.id }), found.kind == .strength {
                found.exercises.sort { $0.order < $1.order }
                day = found
                saved = found
            } else {
                isMissing = true
            }
            hasLoaded = true
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire cette routine.", bundle: .module)
        }
    }

    /// Reloads the user's exercises (archived ones included), the profile and the settings: a custom exercise created from the
    /// library is then known before being added.
    public func refreshReferences() async throws {
        let userExercises = try await environment.userExercises.all(includeArchived: true)
        directory = ExerciseDirectory(library: environment.library, userExercises: userExercises)
        profile = try await environment.profiles.load()
        // Two settings for the same exercise (iCloud restore): the most recent one, like `settings(for:)`.
        settings = try await environment.exerciseSettings.all().latestByExercise
    }

    /// The library in multiple-choice mode, on the same environment as the editor.
    public func libraryModel() -> LibraryModel {
        LibraryModel(environment: environment, mode: .pick(multiple: true))
    }

    // MARK: - Reading

    public var estimatedMinutes: Int {
        SessionSummary.make(day: day, directory: directory).estimatedMinutes
    }

    /// The problems of each exercise that has some, by position in the routine.
    public var issues: [Int: [RoutineIssue]] {
        // The fallback stations of a mixed day are not edited here.
        guard !day.isMixed else { return [:] }
        var result: [Int: [RoutineIssue]] = [:]
        for (index, exercise) in day.exercises.enumerated() {
            let found = RoutineRules.issues(in: exercise, tracksDuration: tracksDuration(exercise.exercise))
            if !found.isEmpty { result[index] = found }
        }
        return result
    }

    /// True if the draft differs from what is saved; for a mixed day, only its name counts.
    public var hasChanges: Bool {
        day.isMixed ? day.name != saved.name : day != saved
    }

    public var canSave: Bool {
        hasChanges && issues.isEmpty && !trimmedName.isEmpty
    }

    /// The name of the exercise, or « Exercice inconnu » if the directory no longer knows it.
    public func name(of reference: ExerciseReference) -> String {
        directory.info(reference)?.name ?? String(localized: "Exercice inconnu", bundle: .module)
    }

    /// A held exercise is counted in seconds rather than in reps.
    public func tracksDuration(_ reference: ExerciseReference) -> Bool {
        directory.info(reference)?.tracksDuration ?? false
    }

    /// A cardio machine is set by the minute.
    public func isCardio(_ reference: ExerciseReference) -> Bool {
        directory.info(reference)?.pattern.isCardio ?? false
    }

    /// True if the exercise `index` is in a superset with the next one.
    public func isSuperset(at index: Int) -> Bool {
        guard day.exercises.indices.contains(index), day.exercises.indices.contains(index + 1),
              let group = day.exercises[index].supersetGroup else { return false }
        return day.exercises[index + 1].supersetGroup == group
    }

    /// The link with the next one can always be undone; it can be made as long as the resulting group does not exceed five exercises.
    public func canToggleSuperset(at index: Int) -> Bool {
        isSuperset(at: index) || RoutineEditor.canLink(at: index, in: day)
    }

    /// « A1 », « A2 », « A3 »: the marker of the exercise `index` in its superset, `nil` outside a group.
    public func supersetLabel(at index: Int) -> String? {
        let labels = SupersetLabel.labels(for: day.exercises.map(\.supersetGroup))
        return labels.indices.contains(index) ? labels[index] : nil
    }

    /// The increment of the exercise: its setting, otherwise the default of the exercise bounded by the one of the profile.
    public func increment(for reference: ExerciseReference) -> Double {
        let chosen = settings[reference]
        guard let info = directory.info(reference) else { return chosen?.incrementKg ?? Self.fallbackIncrementKg }
        return IncrementResolver.increment(for: info, settings: chosen, profile: profile)
    }

    // MARK: - Draft

    public func rename(_ name: String) {
        day.name = name
    }

    public func add(_ references: [ExerciseReference]) {
        day = RoutineEditor.add(references, to: day, directory: directory)
    }

    public func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        day = RoutineEditor.move(fromOffsets: offsets, toOffset: destination, in: day)
    }

    public func remove(at index: Int) {
        day = RoutineEditor.remove(at: index, from: day)
    }

    public func toggleSuperset(at index: Int) {
        day = RoutineEditor.toggleSuperset(at: index, in: day)
    }

    public func setSets(_ count: Int, at index: Int) {
        day = RoutineEditor.setSets(count, at: index, in: day)
    }

    /// Sets the range of the exercise. No effect with a range per set: the range of the exercise then follows from it.
    public func setRange(_ range: SetTarget, at index: Int) {
        guard day.exercises.indices.contains(index), day.exercises[index].setTargets == nil else { return }
        day.exercises[index].repsMin = range.repsMin
        day.exercises[index].repsMax = range.repsMax
    }

    public func setPerSetTargets(_ enabled: Bool, at index: Int) {
        day = RoutineEditor.setPerSetTargets(enabled, at: index, in: day)
    }

    public func updateSetTarget(_ target: SetTarget, set: Int, at index: Int) {
        day = RoutineEditor.updateSetTarget(target, set: set, at: index, in: day)
    }

    public func setRPE(_ rpe: Double, at index: Int) {
        guard day.exercises.indices.contains(index) else { return }
        day.exercises[index].targetRPE = rpe
    }

    public func setRest(_ seconds: Int, at index: Int) {
        guard day.exercises.indices.contains(index) else { return }
        day.exercises[index].restSeconds = seconds
    }

    // MARK: - Saving

    /// Saves the routine in its program. Refused (`invalid`) while an exercise is out of bounds or the name is empty.
    public func save() async throws {
        guard !isMissing else { throw RoutineEditorError.missing }
        let name = trimmedName
        guard issues.isEmpty, !name.isEmpty else { throw RoutineEditorError.invalid }
        guard let program = try await environment.programs.program(id: programID),
              let stored = program.days.first(where: { $0.id == day.id }) else { throw RoutineEditorError.missing }
        // A mixed day is only renamed: its circuit and its fallback stations stay as stored.
        var draft = stored.isMixed ? stored : day
        draft.name = name
        let updated = ProgramEditor.replaceDay(draft, in: program, now: environment.now())
        try await environment.programs.save(updated)
        if let stored = updated.days.first(where: { $0.id == draft.id }) {
            day = stored
            saved = stored
        }
    }

    /// Writes the increment of the exercise, rounded to the quarter kilo between 0.25 and 20 kg. The other settings are kept.
    public func setIncrement(_ kg: Double, for reference: ExerciseReference) async {
        do {
            let written = try await IncrementStore(settings: environment.exerciseSettings)
                .save(kg, for: reference, now: environment.now())
            settings[reference] = written
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer l'incrément.", bundle: .module)
        }
    }

    private var trimmedName: String {
        day.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
