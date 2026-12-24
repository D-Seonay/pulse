import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import Synchronization

public enum ActiveSessionError: Error, Equatable {
    /// A session is already saved, readable or not: resume it or abandon it first.
    case alreadyInProgress
    /// No readable session in progress.
    case noSession
    /// The change could not be saved: the saved session stays the one from before, without notification or Live Activity.
    case notStored
    /// « Terminer » with no validated set: nothing to save, the session is abandoned (issue #205).
    case nothingValidated
}

/// The only path to the session in progress (spec M4 §14 to §16): the live session screen, the Live Activity buttons and the resume
/// after a relaunch go through it. All its calls go one after the other through a single queue; each change is
/// saved in the snapshot before handing back, then the rest, its notification and the Live Activity follow.
public final class ActiveSessionService: Sendable {
    /// The latest sessions read at least per exercise at launch: two outside deload for repeated failures, one more in
    /// case the most recent is a deload. `WorkoutRepository.planningSessions` reads further back when needed.
    public static let recentSessionCount = 3
    /// How long the record sound keeps an exercise's history before reading it again (#291).
    public static let recordHistoryLifetime: TimeInterval = 15 * 60

    let store: any ActiveSessionStore
    let workouts: any WorkoutRepository
    let profiles: any ProfileRepository
    let settings: any ExerciseSettingsRepository
    let userExercises: any UserExerciseRepository
    let records: RecordsService
    let library: ContentLibrary
    let restNotifier: any RestTimerNotifying
    let activity: any SessionActivityControlling
    let calendar: Calendar
    let now: @Sendable () -> Date
    /// Writing finished sessions to Apple Health (spec M4 §19.5); `nil` without Apple Health. The history uses it
    /// also to delete the workout of a deleted session.
    public let health: HealthWorkoutExporter?
    /// The session photos; `nil` without photos. Only abandoning an unsaved session uses it, to erase the
    /// photos taken during the session.
    let sessionPhotos: (any SessionPhotoRepository)?
    /// Pains over the year (#245): the proposed replacements avoid the areas of active episodes, and an exercise that
    /// comes back after a healed pain restarts lighter. `nil`: only the profile's pains count.
    let pains: PainService?
    /// Anonymous usage statistics: a session started, finished or abandoned (docs/analytics.md).
    let analytics: any AnalyticsTracking
    let queue = SerialTaskQueue()
    /// The history read by the record sound (#291), kept for the session in progress: one read per exercise and per session,
    /// instead of one at each validated set.
    let recordHistory = Mutex(RecordHistoryCache())

    public init(store: any ActiveSessionStore, workouts: any WorkoutRepository, profiles: any ProfileRepository,
                settings: any ExerciseSettingsRepository, userExercises: any UserExerciseRepository, records: RecordsService,
                library: ContentLibrary, restNotifier: any RestTimerNotifying, activity: any SessionActivityControlling,
                calendar: Calendar, now: @escaping @Sendable () -> Date, health: HealthWorkoutExporter? = nil,
                sessionPhotos: (any SessionPhotoRepository)? = nil, pains: PainService? = nil,
                analytics: any AnalyticsTracking = NoAnalytics()) {
        self.store = store
        self.workouts = workouts
        self.profiles = profiles
        self.settings = settings
        self.userExercises = userExercises
        self.records = records
        self.library = library
        self.restNotifier = restNotifier
        self.activity = activity
        self.calendar = calendar
        self.now = now
        self.health = health
        self.sessionPhotos = sessionPhotos
        self.pains = pains
        self.analytics = analytics
    }

    /// The session in progress, or `nil` without a readable snapshot. A finished rest is cleared, saved, and its notification cancelled;
    /// `lastActionAt` does not move, a resume not being an action.
    public func current() async -> LiveSession? {
        let resumed = try? await queue.run { () async throws -> LiveSession? in
            guard let loaded = try await self.loadSession() else { return nil }
            let now = self.now()
            var session = loaded
            session.clearRest(endedBy: now)
            guard session != loaded else { return loaded }
            // A write failure does not prevent the resume: the next change will rewrite the session.
            try? await self.save(session, at: now)
            await self.publish(from: loaded, to: session)
            return session
        }
        return resumed ?? nil
    }

    /// Ends the session Live Activities that no longer match the session in progress (spec M4 §15.3). The snapshot is read
    /// in the same queue operation: a start that goes through just before keeps its activity.
    public func closeStaleActivities() async {
        _ = try? await queue.run {
            await self.activity.endAll(except: try? await self.loadSession()?.id)
        }
    }

    /// Plans the session, saves it, then starts the Live Activity, except for a past session. A readable session already
    /// in progress blocks the start; an unreadable snapshot, which can never be resumed, is erased with its Live Activity
    /// and its notification.
    public func start(_ launch: SessionLaunch) async throws -> LiveSession {
        try await queue.run {
            try await self.discardUnreadableSnapshot()
            let directory = try await self.directory()
            let profile = try await self.profiles.load()
            var history: [ExerciseReference: [WorkoutSet]] = [:]
            var settingsByExercise: [ExerciseReference: ExerciseSettings] = [:]
            var recent: [ExerciseReference: [RecentExerciseSession]] = [:]
            let historyLimit = min(launch.past?.start ?? .distantFuture, launch.historyLimit ?? .distantFuture)
            for reference in launch.day?.exercises.map(\.exercise) ?? [] where history[reference] == nil {
                history[reference] = try await self.workouts.lastSets(for: reference, startedBefore: historyLimit)
                settingsByExercise[reference] = try await self.settings.settings(for: reference)
                // The break and the note are read on all the earlier sessions, deload in progress included.
                recent[reference] = try await self.workouts.planningSessions(
                    for: reference, startedBefore: launch.past?.start ?? .distantFuture, lastSets: history[reference] ?? [])
            }
            let start = launch.past?.start ?? self.now()
            let plateaus = try await self.plateaus(of: Array(history.keys), before: start, directory: directory)
            // A session entered after the fact does not restart lighter: it already happened.
            let painReturns = launch.past == nil ? await self.painReturns(recent: recent, at: start) : []
            var session = LiveSessionPlanner.session(for: launch, directory: directory, history: history,
                                                     settings: settingsByExercise, profile: profile, now: self.now(),
                                                     recent: recent, calendar: self.calendar, plateaus: plateaus,
                                                     painReturns: painReturns)
            // The settings of today's exercises are already read, absent settings included.
            let known = Dictionary(uniqueKeysWithValues: history.keys.map { ($0, settingsByExercise[$0]) })
            session.exercises = try await self.freezingLongTermGoals(of: session.exercises, start: session.startedAt,
                                                                     known: known)
            try await self.save(session, at: session.lastActionAt)
            if !session.isPastEntry { await self.activity.start(Self.activityState(for: session)) }
            self.analytics.track(.workoutStarted(past: session.isPastEntry, fromProgram: launch.day != nil))
            return session
        }
    }

    /// The exercises to add to the session, planned with their history, the day's increase rule and, in a deload, the load
    /// decrease of the launch. The session is not changed: `apply(.addExercises(_:))` adds them.
    public func newExercises(_ references: [ExerciseReference]) async throws -> [LiveExercise] {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            let directory = try await self.directory()
            let profile = try await self.profiles.load()
            var added: [LiveExercise] = []
            var known: [ExerciseReference: ExerciseSettings?] = [:]
            // A muscle already worked in the session is not warmed up a second time (spec M4 §8.3).
            var worked = Set(session.exercises.flatMap { directory.info($0.exercise)?.primaryMuscles ?? [] })
            let plateaus = try await self.plateaus(of: references, before: session.startedAt, directory: directory)
            let episodes = session.isPastEntry ? [] : await self.pains?.episodesOrNone() ?? []
            for reference in references {
                let history = try await self.workouts.lastSets(for: reference, startedBefore: session.proposalHistoryLimit)
                let settings = try await self.settings.settings(for: reference)
                known[reference] = .some(settings)
                let recent = try await self.workouts.planningSessions(for: reference, startedBefore: session.historyLimit,
                                                                      lastSets: history)
                let painReturn = self.pains?.returningExercises([reference: recent], episodes: episodes,
                                                                now: session.startedAt).contains(reference) ?? false
                let illnessReturn = self.isIllnessReturn(reference, recent: recent, in: session, profile: profile)
                added.append(LiveSessionPlanner.exercise(
                    reference, directory: directory, history: history,
                    settings: settings, profile: profile, policy: session.policy,
                    workedMuscles: worked, loadFactor: session.addedLoadFactor, recent: recent,
                    now: session.startedAt, calendar: self.calendar, plateau: plateaus.contains(reference),
                    painReturn: painReturn, illnessReturn: illnessReturn))
                worked.formUnion(directory.info(reference)?.primaryMuscles ?? [])
            }
            return try await self.freezingLongTermGoals(of: added, start: session.startedAt, known: known)
        }
    }

    /// Rereads the long-term targets of the detail screen and updates those of the session in progress, when the detail screen
    /// opened in session closes: a target set after the start is frozen, a changed target replaces the old one, a removed target
    /// disappears. Without a change, the session is not rewritten. `lastActionAt` does not move: it is not a session gesture.
    public func refreshLongTermGoals() async throws -> LiveSession {
        try await queue.run {
            guard let loaded = try await self.loadSession() else { throw ActiveSessionError.noSession }
            var session = loaded
            session.exercises = try await self.freezingLongTermGoals(of: loaded.exercises, start: loaded.startedAt)
            guard session != loaded else { return loaded }
            try await self.save(session, at: self.now())
            return session
        }
    }

    /// `exercises` with the long-term target of their detail screen, frozen if it was not yet reached at the start of the session
    /// (`LiveExercise.pendingLongTermGoal`), otherwise without a target. `known` gives the settings already read, absence included
    /// (`.some(nil)`); the others are read here. The history is read once, and only if there is a target to freeze,
    /// from the day before the oldest setting: a set validated after the setting may belong to a session
    /// started just before.
    func freezingLongTermGoals(of exercises: [LiveExercise], start: Date,
                               known: [ExerciseReference: ExerciseSettings?] = [:]) async throws -> [LiveExercise] {
        var goals: [ExerciseReference: LongTermGoal] = [:]
        var read: Set<ExerciseReference> = []
        for exercise in exercises where exercise.holdsLongTermGoal && read.insert(exercise.exercise).inserted {
            let exerciseSettings = if let settings = known[exercise.exercise] {
                settings
            } else {
                try await settings.settings(for: exercise.exercise)
            }
            if let goal = exerciseSettings?.longTermGoal, goal.isValid { goals[exercise.exercise] = goal }
        }
        var history: [WorkoutSession] = []
        if let earliest = goals.values.map(\.setAt).min() {
            let from = calendar.date(byAdding: .day, value: -1, to: earliest) ?? earliest
            if from < start { history = try await workouts.sessions(from: from, to: start) }
        }
        return exercises.map { exercise in
            var frozen = exercise
            frozen.longTermGoal = LiveExercise.pendingLongTermGoal(goals[exercise.exercise], for: exercise, history: history)
            return frozen
        }
    }

    /// The exercises of `references` on a plateau at the start of a session begun at `start`, read from the sessions of the
    /// `PlateauDetector.planningHistoryDays` days before: their loads drop (`LoadDropRule`).
    private func plateaus(of references: [ExerciseReference], before start: Date,
                          directory: ExerciseDirectory) async throws -> Set<ExerciseReference> {
        guard !references.isEmpty else { return [] }
        let from = calendar.date(byAdding: .day, value: -PlateauDetector.planningHistoryDays, to: start) ?? .distantPast
        let sessions = try await workouts.sessions(from: from, to: start)
        return PlateauDetector.plateaus(of: references, in: sessions, directory: directory, now: start, calendar: calendar)
    }

    /// Saves the exercise's warm-up set count in its settings, for all routines; `nil` goes back to automatic. The session in
    /// progress changes it with `apply(.setWarmupCount(…))`.
    public func saveWarmupCount(_ count: Int?, for reference: ExerciseReference) async throws {
        try await queue.run {
            let now = self.now()
            var settings = try await self.settings.settings(for: reference)
                ?? ExerciseSettings(exercise: reference, createdAt: now, updatedAt: now)
            settings.warmupSetCount = count
            settings.updatedAt = now
            try await self.settings.save(settings)
        }
    }

    /// Saves the exercise's load increment in its settings, for all routines and the next sessions, like the exercise detail
    /// screen. The session in progress changes it with `apply(.setIncrement(…))`. A zero or negative increment is not saved.
    public func saveIncrement(_ incrementKg: Double, for reference: ExerciseReference) async throws {
        guard incrementKg > 0 else { return }
        try await queue.run {
            let now = self.now()
            var settings = try await self.settings.settings(for: reference)
                ?? ExerciseSettings(exercise: reference, createdAt: now, updatedAt: now)
            settings.incrementKg = incrementKg
            settings.updatedAt = now
            try await self.settings.save(settings)
        }
    }

    /// An exercise's bar (the saved one, otherwise guessed from the directory, otherwise the Olympic bar), the weight of each
    /// bar and the plates of the profile; without a profile, those of a typical gym (usual bars, plates from 25 to 1.25 kg).
    public func barSetup(for reference: ExerciseReference) async throws -> BarSetup {
        let profile = try await profiles.load() ?? UserProfile(createdAt: now(), updatedAt: now())
        let chosen = try await settings.settings(for: reference)?.barType
        let guessed = try await guessedBar(for: reference)
        let weights = Dictionary(uniqueKeysWithValues: BarType.allCases.map { ($0, profile.barWeightKg(for: $0)) })
        return BarSetup(bar: chosen ?? guessed, barWeightsKg: weights, platesKg: profile.availablePlatesKg)
    }

    /// Saves the bar chosen in the calculator for the exercise; the guessed bar clears the choice, so that the exercise follows
    /// detection again. The guessed bar is read from the directory: the bar of a started session is already the resolved bar,
    /// choice included, and taking it for the guessed bar would clear the choice at the next session. The other settings of
    /// the exercise are kept.
    public func saveBarType(_ bar: BarType, for reference: ExerciseReference) async throws {
        try await queue.run {
            let now = self.now()
            let remembered: BarType? = try await bar == self.guessedBar(for: reference) ? nil : bar
            let current = try await self.settings.settings(for: reference)
            guard current?.barType != remembered else { return }
            var settings = current ?? ExerciseSettings(exercise: reference, createdAt: now, updatedAt: now)
            settings.barType = remembered
            settings.updatedAt = now
            try await self.settings.save(settings)
        }
    }

    /// The bar the exercise lets us guess (equipment, name), with no saved choice; the Olympic bar when none is guessed.
    private func guessedBar(for reference: ExerciseReference) async throws -> BarType {
        try await directory().info(reference)?.guessedBarType ?? .olympic
    }

    /// Saves the available plates in the profile, positive and from heaviest to lightest. Without a profile, nothing is saved.
    /// The weight of the bars is set in Settings.
    public func savePlates(_ platesKg: [Double]) async throws {
        try await queue.run {
            let now = self.now()
            let plates = platesKg.filter { $0 > 0 }.sorted(by: >)
            try await self.profiles.update { profile in
                profile.availablePlatesKg = plates
                profile.updatedAt = now
            }
        }
    }

    /// Applies the gesture, sets `lastActionAt`, saves the session, then sets the notification and the Live Activity. A past
    /// session has no rest.
    public func apply(_ change: LiveSessionChange) async throws -> LiveSession {
        try await queue.run {
            guard let loaded = try await self.loadSession() else { throw ActiveSessionError.noSession }
            return try await self.apply(change, to: loaded)
        }
    }

    /// The body of `apply(_:)`, on the already loaded session, to call from a queue operation.
    func apply(_ change: LiveSessionChange, to loaded: LiveSession) async throws -> LiveSession {
        let now = self.now()
        var session = loaded
        session.clearRest(endedBy: now)
        let before = session
        session.applyStructure(change, now: now)
        session.rest = session.isPastEntry ? nil : Self.rest(after: change, before: before, session: session, now: now)
        session.lastActionAt = now
        try await save(session, at: now)
        await publish(from: loaded, to: session)
        return session
    }

    /// Throws `alreadyInProgress` if a readable session is saved; clears an unreadable snapshot (unknown format, corrupted
    /// write), ends any session Live Activity and cancels the rest notification.
    private func discardUnreadableSnapshot() async throws {
        guard let snapshot = try await store.load() else { return }
        guard LiveSession.decode(snapshot.payload) == nil else { throw ActiveSessionError.alreadyInProgress }
        try await store.clear()
        await activity.endAll(except: nil)
        await restNotifier.cancelRestEnd()
    }

    func save(_ session: LiveSession, at date: Date) async throws {
        do {
            let snapshot = ActiveSessionSnapshot(id: session.id, startedAt: session.startedAt, updatedAt: date,
                                                 payload: try session.encoded())
            try await store.save(snapshot)
        } catch {
            throw ActiveSessionError.notStored
        }
    }
}

extension ActiveSessionService {
    /// The snapshot's session, or `nil` without a snapshot or if it is unreadable.
    func loadSession() async throws -> LiveSession? {
        guard let snapshot = try await store.load() else { return nil }
        return LiveSession.decode(snapshot.payload)
    }

    /// Archived exercises stay known: a routine or a history can still name them.
    func directory() async throws -> ExerciseDirectory {
        ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
    }

    /// The exercises of the launch that come back after a healed pain (#245); none without a pain service.
    func painReturns(recent: [ExerciseReference: [RecentExerciseSession]], at start: Date) async -> Set<ExerciseReference> {
        guard let pains else { return [] }
        return pains.returningExercises(recent, episodes: await pains.episodesOrNone(), now: start)
    }

    /// True when `reference`, added to `session`, comes back for the first time after an illness break (`IllnessReturn`); never
    /// in a session logged afterwards.
    func isIllnessReturn(_ reference: ExerciseReference, recent: [RecentExerciseSession], in session: LiveSession,
                         profile: UserProfile?) -> Bool {
        guard !session.isPastEntry else { return false }
        return IllnessReturn.exercises(recent: [reference: recent], breaks: profile?.trainingBreaks ?? [], start: session.startedAt,
                                       calendar: calendar).contains(reference)
    }
}
