import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine
import Synchronization

public enum ActiveSessionError: Error, Equatable {
    /// Une séance est déjà enregistrée, lisible ou non : la reprendre ou l'abandonner d'abord.
    case alreadyInProgress
    /// Aucune séance lisible en cours.
    case noSession
    /// Le changement n'a pas pu être enregistré : la séance enregistrée reste celle d'avant, sans notification ni Live Activity.
    case notStored
    /// « Terminer » sans aucune série validée : rien à enregistrer, la séance s'abandonne (issue #205).
    case nothingValidated
}

/// Le seul chemin vers la séance en cours (spec M4 §14 à §16) : l'écran de séance, les boutons de la Live Activity et la reprise
/// après une relance passent par lui. Tous ses appels passent l'un après l'autre par une même file ; chaque changement est
/// enregistré dans le snapshot avant de rendre la main, puis le repos, sa notification et la Live Activity suivent.
public final class ActiveSessionService: Sendable {
    /// Les dernières séances lues au moins par exercice au lancement : deux hors décharge pour les échecs répétés, une de plus au
    /// cas où la plus récente serait une décharge. `WorkoutRepository.planningSessions` lit plus loin quand il le faut.
    public static let recentSessionCount = 3
    /// Combien de temps le son des records garde l'historique d'un exercice avant de le relire (#291).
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
    /// L'écriture des séances terminées dans Apple Santé (spec M4 §19.5) ; `nil` sans Apple Santé. L'historique s'en sert
    /// aussi pour supprimer l'entraînement d'une séance supprimée.
    public let health: HealthWorkoutExporter?
    /// Les photos des séances ; `nil` sans photos. Seul l'abandon d'une séance non enregistrée s'en sert, pour effacer les
    /// photos prises pendant la séance.
    let sessionPhotos: (any SessionPhotoRepository)?
    /// Les douleurs en cours d'année (#245) : les remplaçants proposés évitent les zones des épisodes actifs, et un exercice qui
    /// revient après une douleur guérie repart plus léger. `nil` : seules les douleurs du profil comptent.
    let pains: PainService?
    /// Anonymous usage statistics: a session started, finished or abandoned (docs/analytics.md).
    let analytics: any AnalyticsTracking
    let queue = SerialTaskQueue()
    /// L'historique lu par le son des records (#291), gardé pour la séance en cours : une lecture par exercice et par séance,
    /// au lieu d'une à chaque série validée.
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

    /// La séance en cours, ou `nil` sans snapshot lisible. Un repos fini est effacé, enregistré, et sa notification annulée ;
    /// `lastActionAt` ne bouge pas, une reprise n'étant pas une action.
    public func current() async -> LiveSession? {
        let resumed = try? await queue.run { () async throws -> LiveSession? in
            guard let loaded = try await self.loadSession() else { return nil }
            let now = self.now()
            var session = loaded
            session.clearRest(endedBy: now)
            guard session != loaded else { return loaded }
            // Un échec d'écriture n'empêche pas la reprise : le prochain changement réécrira la séance.
            try? await self.save(session, at: now)
            await self.publish(from: loaded, to: session)
            return session
        }
        return resumed ?? nil
    }

    /// Termine les Live Activities de séance qui ne correspondent plus à la séance en cours (spec M4 §15.3). Le snapshot est lu
    /// dans la même opération de la file : un démarrage qui passe juste avant garde son activité.
    public func closeStaleActivities() async {
        _ = try? await queue.run {
            await self.activity.endAll(except: try? await self.loadSession()?.id)
        }
    }

    /// Planifie la séance, l'enregistre, puis démarre la Live Activity, sauf pour une séance passée. Une séance lisible déjà
    /// en cours bloque le départ ; un snapshot illisible, qui ne pourra jamais être repris, est effacé avec sa Live Activity
    /// et sa notification.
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
                // La pause et la note se lisent sur toutes les séances d'avant, décharge en cours comprise.
                recent[reference] = try await self.workouts.planningSessions(
                    for: reference, startedBefore: launch.past?.start ?? .distantFuture, lastSets: history[reference] ?? [])
            }
            let start = launch.past?.start ?? self.now()
            let plateaus = try await self.plateaus(of: Array(history.keys), before: start, directory: directory)
            // Une séance saisie après coup ne reprend pas plus léger : elle a déjà eu lieu.
            let painReturns = launch.past == nil ? await self.painReturns(recent: recent, at: start) : []
            var session = LiveSessionPlanner.session(for: launch, directory: directory, history: history,
                                                     settings: settingsByExercise, profile: profile, now: self.now(),
                                                     recent: recent, calendar: self.calendar, plateaus: plateaus,
                                                     painReturns: painReturns)
            // Les réglages des exercices du jour sont déjà lus, réglage absent compris.
            let known = Dictionary(uniqueKeysWithValues: history.keys.map { ($0, settingsByExercise[$0]) })
            session.exercises = try await self.freezingLongTermGoals(of: session.exercises, start: session.startedAt,
                                                                     known: known)
            try await self.save(session, at: session.lastActionAt)
            if !session.isPastEntry { await self.activity.start(Self.activityState(for: session)) }
            self.analytics.track(.workoutStarted(past: session.isPastEntry, fromProgram: launch.day != nil))
            return session
        }
    }

    /// Les exercices à ajouter en séance, planifiés avec leur historique, la règle de hausse du jour et, en décharge, la baisse
    /// de charge du lancement. La séance n'est pas changée : `apply(.addExercises(_:))` les ajoute.
    public func newExercises(_ references: [ExerciseReference]) async throws -> [LiveExercise] {
        try await queue.run {
            guard let session = try await self.loadSession() else { throw ActiveSessionError.noSession }
            let directory = try await self.directory()
            let profile = try await self.profiles.load()
            var added: [LiveExercise] = []
            var known: [ExerciseReference: ExerciseSettings?] = [:]
            // Un muscle déjà travaillé dans la séance n'est pas échauffé une seconde fois (spec M4 §8.3).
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

    /// Relit les objectifs à long terme de la fiche et met à jour ceux de la séance en cours, à la fermeture de la fiche
    /// ouverte en séance : un objectif fixé après le début est figé, un objectif modifié remplace l'ancien, un objectif retiré
    /// disparaît. Sans changement, la séance n'est pas réécrite. `lastActionAt` ne bouge pas : ce n'est pas un geste de séance.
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

    /// `exercises` avec l'objectif à long terme de leur fiche, figé s'il n'était pas encore atteint au début de la séance
    /// (`LiveExercise.pendingLongTermGoal`), sinon sans objectif. `known` donne les réglages déjà lus, absence comprise
    /// (`.some(nil)`) ; les autres sont lus ici. L'historique est lu une fois, et seulement s'il y a un objectif à figer,
    /// depuis la veille de la fixation la plus ancienne : une série validée après la fixation peut appartenir à une séance
    /// commencée juste avant.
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

    /// Les exercices de `references` en plateau au début d'une séance commencée à `start`, lus sur les séances des
    /// `PlateauDetector.planningHistoryDays` jours d'avant : leurs charges baissent (`LoadDropRule`).
    private func plateaus(of references: [ExerciseReference], before start: Date,
                          directory: ExerciseDirectory) async throws -> Set<ExerciseReference> {
        guard !references.isEmpty else { return [] }
        let from = calendar.date(byAdding: .day, value: -PlateauDetector.planningHistoryDays, to: start) ?? .distantPast
        let sessions = try await workouts.sessions(from: from, to: start)
        return PlateauDetector.plateaus(of: references, in: sessions, directory: directory, now: start, calendar: calendar)
    }

    /// Enregistre le nombre de séries d'échauffement de l'exercice dans ses réglages, pour toutes les routines ; `nil` revient
    /// à l'automatique. La séance en cours change par `apply(.setWarmupCount(…))`.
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

    /// Enregistre l'incrément de charge de l'exercice dans ses réglages, pour toutes les routines et les prochaines séances, comme
    /// la fiche exercice. La séance en cours change par `apply(.setIncrement(…))`. Un incrément nul ou négatif n'est pas enregistré.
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

    /// La barre d'un exercice (retenue, sinon devinée d'après l'annuaire, sinon l'olympique), le poids de chaque barre et les
    /// disques du profil ; sans profil, ceux d'une salle courante (barres usuelles, disques de 25 à 1,25 kg).
    public func barSetup(for reference: ExerciseReference) async throws -> BarSetup {
        let profile = try await profiles.load() ?? UserProfile(createdAt: now(), updatedAt: now())
        let chosen = try await settings.settings(for: reference)?.barType
        let guessed = try await guessedBar(for: reference)
        let weights = Dictionary(uniqueKeysWithValues: BarType.allCases.map { ($0, profile.barWeightKg(for: $0)) })
        return BarSetup(bar: chosen ?? guessed, barWeightsKg: weights, platesKg: profile.availablePlatesKg)
    }

    /// Retient la barre choisie dans le calculateur pour l'exercice ; la barre devinée efface le choix, pour que l'exercice suive
    /// de nouveau la détection. La barre devinée se lit dans l'annuaire : la barre d'une séance lancée est déjà la barre résolue,
    /// choix inclus, et la prendre pour la barre devinée effacerait le choix à la séance suivante. Les autres réglages de
    /// l'exercice sont gardés.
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

    /// La barre que l'exercice laisse deviner (matériel, nom), sans choix retenu ; l'olympique sans barre devinée.
    private func guessedBar(for reference: ExerciseReference) async throws -> BarType {
        try await directory().info(reference)?.guessedBarType ?? .olympic
    }

    /// Enregistre les disques disponibles dans le profil, positifs et du plus lourd au plus léger. Sans profil, rien n'est
    /// enregistré. Le poids des barres se règle dans les Paramètres.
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

    /// Applique le geste, pose `lastActionAt`, enregistre la séance, puis règle la notification et la Live Activity. Une séance
    /// passée n'a pas de repos.
    public func apply(_ change: LiveSessionChange) async throws -> LiveSession {
        try await queue.run {
            guard let loaded = try await self.loadSession() else { throw ActiveSessionError.noSession }
            return try await self.apply(change, to: loaded)
        }
    }

    /// Le corps de `apply(_:)`, sur la séance déjà lue, à appeler depuis une opération de la file.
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

    /// Lève `alreadyInProgress` si une séance lisible est enregistrée ; efface un snapshot illisible (format inconnu, écriture
    /// corrompue), termine toute Live Activity de séance et annule la notification de repos.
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
    /// La séance du snapshot, ou `nil` sans snapshot ou s'il est illisible.
    func loadSession() async throws -> LiveSession? {
        guard let snapshot = try await store.load() else { return nil }
        return LiveSession.decode(snapshot.payload)
    }

    /// Les exercices archivés restent connus : une routine ou un historique peut encore les nommer.
    func directory() async throws -> ExerciseDirectory {
        ExerciseDirectory(library: library, userExercises: try await userExercises.all(includeArchived: true))
    }

    /// Les exercices du lancement qui reviennent après une douleur guérie (#245) ; aucun sans service des douleurs.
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
