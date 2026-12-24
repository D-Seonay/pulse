import Foundation
import Observation
import PhotosFeature
import PulseDomain
import PulseServices
import TrainFeature

/// The state of the live session screen: the session in progress, the field the keypad edits, and the gestures that become
/// `LiveSessionChange` (spec M4 §14.3 to §14.5, §15.1). Each gesture goes through `ActiveSessionService.apply` and takes
/// the session it returns; an error leaves the session as it was and shows in `errorMessage`.
@MainActor
@Observable
public final class LiveSessionModel {
    public private(set) var session: LiveSession
    /// The field the keypad edits; `nil` when the keypad is closed.
    public private(set) var focus: KeypadField?
    public private(set) var keypad = KeypadInput(field: .weight, increment: 2.5)
    public internal(set) var errorMessage: String?
    /// True during an exercise replacement: a second tap in « Remplacer » is ignored (issue #204).
    public internal(set) var isReplacing = false
    /// The validated set whose deletion awaits a confirmation (`requestDeleteSet(_:)`), which its exercise card presents;
    /// `nil` without a request (`LiveSessionModel+DeleteSet.swift`).
    public internal(set) var setAwaitingDeletion: UUID?
    /// The request to open the rest timer full screen (issue #184), which the view presents. Opened and closed by
    /// `openRestFullScreen()` and `closeRestFullScreen()` (`LiveSessionModel+RestFullScreen.swift`).
    public internal(set) var isRestFullScreen = false
    /// True between the appearance and the disappearance of the full screen on screen: the screen sleep and the orientation
    /// follow this flag, not the request.
    @ObservationIgnored var isRestScreenShown = false
    /// The time of the open request: left a second without being shown, it is considered lost.
    @ObservationIgnored var restFullScreenRequestedAt: Date?
    /// The request made again on the next turn when the ring finds a lost request.
    @ObservationIgnored var restFullScreenReopen: Task<Void, Never>?
    public var isSaving: Bool { pendingChanges > 0 }
    /// The session photos, taken under the identifier of the saved session (`ActiveSessionService.finish` keeps it). The recap
    /// reuses this model. `nil` without a photos service and for an after-the-fact entry: the factory for past sessions does
    /// not receive the photos repository, which would not be cleaned up if the entry were canceled. Photos are then added
    /// from the detail screen of the saved session.
    public let photos: SessionPhotosModel?

    @ObservationIgnored let environment: LiveSessionEnvironment
    @ObservationIgnored let haptics: LiveSessionHaptics
    @ObservationIgnored private var pendingChanges = 0
    /// The start of the rest whose end already triggered a vibration: +30 s does not make it vibrate twice. The screen also
    /// uses it to announce the end of the rest to VoiceOver.
    private(set) var reachedRestEnd: Date?
    /// The last countdown second that triggered a vibration: the `TimelineView` can redraw the same second twice.
    @ObservationIgnored private var lastCountdown: RestCountdownMark?
    /// The rest end sound and the 3-2-1 beeps (#186).
    @ObservationIgnored private var restSound: RestSoundCue
    /// The session sounds; the record sound starts from here (`LiveSessionModel+Record.swift`).
    @ObservationIgnored let sounds: LiveSessionSounds
    /// The sets that already rang their record: unvalidating then revalidating does not replay it.
    @ObservationIgnored var recordSetsRung: Set<UUID> = []

    private struct RestCountdownMark: Equatable {
        var restStartedAt: Date
        var second: Int
    }

    init(session: LiveSession, environment: LiveSessionEnvironment, haptics: LiveSessionHaptics = .system,
         sounds: LiveSessionSounds = .system) {
        self.session = session
        self.environment = environment
        self.haptics = haptics
        self.sounds = sounds
        restSound = RestSoundCue(sounds: sounds, preferences: environment.soundPreferences)
        photos = session.isPastEntry ? nil : environment.train.sessionPhotos.map {
            SessionPhotosModel(service: $0, sessionID: session.id, calendar: environment.calendar)
        }
    }

    /// The environment of the Session tab, for the library in picker mode and the exercise detail screen.
    public var train: TrainEnvironment { environment.train }

    /// Takes a session reread from the service (return to the foreground, Live Activity button), except during a gesture.
    func sync(with session: LiveSession) {
        guard pendingChanges == 0, session.id == self.session.id else { return }
        self.session = session
        closeRestFullScreenIfRestStopped()
    }

    // MARK: Set

    /// The checkmark: validates the set, with a double vibration, or unvalidates it if it already is. Without reps (or
    /// seconds) or suggestion, or without a load for an external-load exercise, it opens the keypad on the missing field
    /// **(builder's choice)**. Validating the set the keypad is editing moves it to the same field of the next unvalidated
    /// set of the exercise, or closes it if there are none left.
    public func tap(set id: UUID) async {
        guard let exercise = session.exercises.first(where: { $0.sets.contains { $0.id == id } }),
              let set = exercise.sets.first(where: { $0.id == id }) else { return }
        if set.completedAt != nil {
            if await perform(.unvalidate(exercise: exercise.id, set: id)) { haptics.soft() }
        } else if let missing = Self.missingField(of: set, in: exercise) {
            focus(KeypadField(exercise: exercise.id, set: id, kind: missing))
        } else {
            let restBefore = session.rest
            guard await perform(.validate(exercise: exercise.id, set: id)) else { return }
            haptics.validation()
            celebrateCompletion(of: exercise.id)
            if let focus, focus.set == id { moveFocus(afterValidating: focus) }
            // The « Repos en plein écran automatiquement » setting: a rest that just started opens full screen.
            if let rest = session.rest, rest != restBefore, environment.restScreen.opensAutomatically() {
                openRestFullScreen()
            }
            await ringIfRecord(set: id)
        }
    }

    /// A validation that finishes the session celebrates it (`sessionDone`); one that only finishes the exercise, `exerciseDone`.
    private func celebrateCompletion(of exercise: UUID) {
        if session.isDone {
            haptics.sessionDone()
        } else if session.exercises.first(where: { $0.id == exercise })?.isDone == true {
            haptics.exerciseDone()
        }
    }

    /// Binds the keypad to this field, on its current value; `nil` closes the keypad.
    public func focus(_ field: KeypadField?) {
        focus = field
        guard let field, let exercise = session.exercises.first(where: { $0.id == field.exercise }),
              let set = exercise.sets.first(where: { $0.id == field.set }) else { return }
        keypad = KeypadInput(field: field.kind, increment: exercise.incrementKg)
        keypad.start(with: Self.value(of: field.kind, in: set))
    }

    /// A keypad key. « Suivant » goes from load to reps (or seconds), then to the next set of the exercise, then closes the
    /// keypad; the other keys edit the value. `onInput` receives the buffer before and after the key, before saving: the
    /// screen tells VoiceOver without waiting for the save.
    public func keypadKey(_ key: KeypadInput.Key, onInput: ((_ before: String, _ after: String) -> Void)? = nil) async {
        guard let focus else { return }
        if key == .next {
            advance(from: focus)
            return
        }
        let before = keypad.text
        let value = keypad.apply(key)
        // A key with no effect (comma on reps, erasing an empty field) does not modify the set.
        guard keypad.text != before else { return }
        onInput?(before, keypad.text)
        haptics.light()
        await save(value, to: focus)
    }

    /// Saves the value of a set field: a load in kilograms, a distance in meters, a duration in seconds.
    func save(_ value: Double?, to field: KeypadField) async {
        switch field.kind {
        case .weight:
            await perform(.edit(exercise: field.exercise, set: field.set, weightKg: .some(value)))
        case .reps:
            await perform(.edit(exercise: field.exercise, set: field.set, reps: .some(value.map { Int($0) })))
        case .duration:
            await perform(.edit(exercise: field.exercise, set: field.set, durationSeconds: .some(value.map { Int($0) })))
        case .distance:
            await perform(.setDistance(exercise: field.exercise, set: field.set, meters: value))
        }
    }

    /// The RPE of a set, from 6 to 10 in steps of 0.5; `nil` clears it. Any other value is ignored.
    public func setRPE(_ rpe: Double?, set: UUID) async {
        if let rpe, !RoutineRules.rpe.contains(rpe) || (rpe * 2).rounded() != rpe * 2 { return }
        guard let exercise = exerciseID(containing: set) else { return }
        haptics.light()
        await perform(.edit(exercise: exercise, set: set, rpe: .some(rpe)))
    }

    public func setType(_ type: SetType, set: UUID) async {
        guard let exercise = exerciseID(containing: set) else { return }
        if await perform(.setType(exercise: exercise, set: set, type)) { haptics.tick() }
    }

    public func addSet(exercise: UUID) async {
        if await perform(.addSet(exercise: exercise)) { haptics.tick() }
    }

    public func deleteSet(_ set: UUID) async {
        guard let exercise = exerciseID(containing: set) else { return }
        if focus?.set == set { focus = nil }
        if await perform(.deleteSet(exercise: exercise, set: set)) { haptics.soft() }
    }

    // MARK: Exercises

    /// Plans the exercises (history and suggested loads) then adds them to the session.
    public func addExercises(_ references: [ExerciseReference]) async {
        guard !references.isEmpty else { return }
        pendingChanges += 1
        defer { pendingChanges -= 1 }
        do {
            let added = try await environment.service.newExercises(references)
            session = try await environment.service.apply(.addExercises(added))
            errorMessage = nil
        } catch {
            errorMessage = Self.saveFailure
        }
    }

    public func removeExercise(_ exercise: UUID) async {
        if focus?.exercise == exercise { focus = nil }
        if await perform(.removeExercise(exercise)) { haptics.soft() }
    }

    public func moveExercise(_ exercise: UUID, by offset: Int) async {
        await perform(.moveExercise(exercise, by: offset))
    }

    public func setNote(_ note: String?, exercise: UUID) async {
        await perform(.setNote(exercise: exercise, note))
    }

    /// Puts back the loads from before today's reduction (comeback, repeated failures) on the sets that remain.
    public func restoreLoads(exercise: UUID) async {
        await perform(.restoreLoads(exercise: exercise))
    }

    /// The load increment of the exercise: the session takes it right away, its settings for later, like the warm-up.
    public func setIncrement(_ incrementKg: Double, exercise: UUID) async {
        guard let reference = session.exercises.first(where: { $0.id == exercise })?.exercise,
              await perform(.setIncrement(exercise: exercise, incrementKg)) else { return }
        // The buffer holds the saved value: reopening the field gives it the new increment.
        if let focus, focus.exercise == exercise { self.focus(focus) }
        do {
            try await environment.service.saveIncrement(incrementKg, for: reference)
        } catch {
            errorMessage = Self.saveFailure
        }
    }

    /// The number of warm-up sets of the exercise: the session takes it right away, its settings for later.
    public func setWarmupCount(_ count: Int?, exercise: UUID) async {
        guard let reference = session.exercises.first(where: { $0.id == exercise })?.exercise,
              await perform(.setWarmupCount(exercise: exercise, count)) else { return }
        do {
            try await environment.service.saveWarmupCount(count, for: reference)
        } catch {
            errorMessage = Self.saveFailure
        }
    }

    /// When the detail screen opened during a session closes: the session picks up the long-term goals set, changed or removed
    /// on the detail screen. The flag is not essential: a failure keeps the session as is, without a message.
    public func refreshLongTermGoals() async {
        pendingChanges += 1
        defer { pendingChanges -= 1 }
        if let refreshed = try? await environment.service.refreshLongTermGoals() { session = refreshed }
    }

    /// The load of the exercise's remaining work sets (plate calculator).
    public func setRemainingLoad(_ weightKg: Double, exercise: UUID) async {
        await perform(.setRemainingLoad(exercise: exercise, weightKg: weightKg))
    }

    // MARK: Internal

    @discardableResult
    func perform(_ change: LiveSessionChange) async -> Bool {
        pendingChanges += 1
        defer { pendingChanges -= 1 }
        do {
            session = try await environment.service.apply(change)
            errorMessage = nil
            closeRestFullScreenIfRestStopped()
            return true
        } catch {
            errorMessage = Self.saveFailure
            return false
        }
    }

    private func exerciseID(containing set: UUID) -> UUID? {
        session.exercises.first { $0.sets.contains { $0.id == set } }?.id
    }

    private func advance(from field: KeypadField) {
        guard let exercise = session.exercises.first(where: { $0.id == field.exercise }),
              let index = exercise.sets.firstIndex(where: { $0.id == field.set }) else {
            focus = nil
            return
        }
        let valueKind: KeypadField.Kind = exercise.tracksDuration ? .duration : .reps
        if field.kind == .weight {
            self.focus(KeypadField(exercise: exercise.id, set: field.set, kind: valueKind))
        } else if field.kind == .duration, !exercise.showsLoad {
            // Cardio machine: the duration, then the distance of the same set.
            self.focus(KeypadField(exercise: exercise.id, set: field.set, kind: .distance))
        } else if index + 1 < exercise.sets.count {
            self.focus(KeypadField(exercise: exercise.id, set: exercise.sets[index + 1].id,
                                   kind: exercise.showsLoad ? .weight : valueKind))
        } else {
            focus = nil
        }
    }

    /// The keypad set was just validated: the same field of the next unvalidated set of the exercise, otherwise the keypad
    /// closes.
    private func moveFocus(afterValidating field: KeypadField) {
        guard let exercise = session.exercises.first(where: { $0.id == field.exercise }),
              let index = exercise.sets.firstIndex(where: { $0.id == field.set }),
              let next = exercise.sets[(index + 1)...].first(where: { $0.completedAt == nil }) else {
            focus = nil
            return
        }
        self.focus(KeypadField(exercise: exercise.id, set: next.id, kind: field.kind))
    }

    static var saveFailure: String {
        String(localized: "Pulse n'a pas pu enregistrer ta séance.", bundle: .module)
    }
}

// MARK: - Rest end seen live

extension LiveSessionModel {
    /// True when the screen sees the current rest end live, and so plays the end sound itself (`RestSoundCue`): the rest end
    /// notification arriving in the foreground stays silent. False without a rest, or when the screen no longer showed it.
    public func isWatchingRestEnd(at now: Date) -> Bool {
        guard let rest = session.rest else { return false }
        return restSound.isWatchingEnd(of: rest, at: now)
    }
}

// MARK: - Validation values

// Outside the class body, which hits the SwiftLint length limit.
extension LiveSessionModel {
    /// The field to fill before validating: the load of an external-load exercise, then the reps or the seconds. The values
    /// are those the validation would take (the suggestion as long as the set is not modified).
    private static func missingField(of set: LiveSet, in exercise: LiveExercise) -> KeypadField.Kind? {
        let source = set.isEdited ? (set.weightKg, set.reps, set.durationSeconds)
            : (set.proposed.weightKg, set.proposed.reps, set.proposed.durationSeconds)
        if exercise.loadKind == .external, source.0 == nil { return .weight }
        if exercise.tracksDuration { return source.2 == nil ? .duration : nil }
        return source.1 == nil ? .reps : nil
    }

    static func value(of kind: KeypadField.Kind, in set: LiveSet) -> Double? {
        switch kind {
        case .weight: set.weightKg
        case .reps: set.reps.map(Double.init)
        case .duration: set.durationSeconds.map(Double.init)
        case .distance: set.distanceMeters
        }
    }
}

// MARK: - Rest

extension LiveSessionModel {
    public func restMinus30() async {
        await perform(.restMinus30)
    }

    public func restPlus30() async {
        await perform(.restPlus30)
    }

    public func skipRest() async {
        await perform(.skipRest)
    }

    /// The rest time left at `now`, or `nil` without a rest or once it is over.
    public func restRemaining(at now: Date) -> TimeInterval? {
        guard let rest = session.rest, rest.endsAt > now else { return nil }
        return rest.endsAt.timeIntervalSince(now)
    }

    /// The screen calls this method every second of the rest: a dry tick for each of the last three (3, 2, 1), only once per
    /// second and per rest, to make the user look up from the phone before the long vibration (and a beep with « Bips 3-2-1 »).
    /// A screen that shows the rest must call it: the end sound depends on it (`RestSoundCue`).
    public func restCountdown(secondsLeft: Int) {
        guard let rest = session.rest, (1...Self.countdownSeconds).contains(secondsLeft),
              reachedRestEnd != rest.startedAt else { return }
        let mark = RestCountdownMark(restStartedAt: rest.startedAt, second: secondsLeft)
        guard lastCountdown != mark else { return }
        lastCountdown = mark
        haptics.tick()
        restSound.countdown(secondsLeft: secondsLeft, of: rest, at: environment.now())
    }

    static let countdownSeconds = 3

    /// The screen calls this method when the rest reaches its end: a long vibration and the end sound, only once per rest,
    /// then the full screen closes. After +30 s, the new end closes it too, without vibrating or ringing a second time.
    public func didReachRestEnd() {
        guard let rest = session.rest else { return }
        if reachedRestEnd != rest.startedAt {
            reachedRestEnd = rest.startedAt
            haptics.restEnded()
            restSound.restEnded(rest, at: environment.now())
        }
        closeRestFullScreen()
    }
}
