import Foundation
import PulseDomain

/// Mène une course : séance HealthKit, points GPS, distance et temps par km, annonces vocales, Live Activity, brouillon de reprise,
/// rappel d'oubli et enregistrement final (spec V2a §4 et §5).
///
/// L'horloge injectée décide des cadences (brouillon, Live Activity, oubli) ; les horodatages des points nourrissent le calcul de la
/// distance. Les points et la FC arrivent par des flux consommés dans des tâches que le service garde et annule à la fin.
public actor RunSessionService {
    /// Sans déplacement hors pause pendant ce temps, la course est sans doute oubliée.
    public static let forgottenAfter: TimeInterval = 30 * 60
    /// Écart minimal entre deux écritures du brouillon au fil des points.
    public static let draftInterval: TimeInterval = 10
    /// Écart minimal entre deux mises à jour de la Live Activity au fil des points, hors passage d'un km.
    public static let activityInterval: TimeInterval = 15
    /// La cadence des tops pendant un fractionné guidé : un bloc en temps se termine à la seconde près, même sans point GPS. Une
    /// fois le fractionné terminé, les tops reviennent à `draftInterval`.
    public static let intervalTick: TimeInterval = 1
    /// Sans point GPS pendant ce temps, le signal est tenu pour perdu : l'état repasse en recherche (issue #206).
    public static let signalLostAfter: TimeInterval = 10
    /// La Live Activity est périmée si rien ne l'a mise à jour depuis ce temps : huit cadences de mise à jour, pour qu'un
    /// ralentissement du système ne la dise pas interrompue à tort.
    public static let activityStaleAfter: TimeInterval = 120
    /// Immobile, le système suspend les points et peut suspendre l'app (#291) : l'activité attend alors le rappel de course
    /// oubliée avant de se dire interrompue.
    public static let stationaryActivityStaleAfter: TimeInterval = forgottenAfter
    /// Sans localisation, rien ne garde l'app éveillée en arrière-plan et le chrono doit tourner seul (#291) : l'activité ne se
    /// dit interrompue qu'après quatre heures sans mise à jour, au lieu de laisser une app tuée tourner jusqu'aux 8 h du système.
    public static let unlocatedActivityStaleAfter: TimeInterval = 4 * 3_600
    /// Les attentes avant chaque relance du flux de localisation fermé par le système : trois essais, puis la course continue
    /// au temps.
    static let locationRestartDelays: [TimeInterval] = [5, 15, 30]
    /// Le rappel d'oubli n'est reprogrammé que si le dernier déplacement a avancé de plus que cela.
    static let reminderStep: TimeInterval = 60

    let recorder: any RunWorkoutRecording
    let location: any RunLocationTracking
    let announcer: any RunAnnouncing
    let activity: any RunActivityControlling
    let reminders: any RunReminderScheduling
    let drafts: any RunDraftStore
    let workouts: any WorkoutRepository
    let tracks: any RunTrackRepository
    let profiles: any ProfileRepository
    let preferences: any RunPreferencesStore
    /// Le cache des meilleurs segments, rempli dès la fin de la course depuis les points bruts et les pauses.
    let bestEfforts: (any RunBestEffortStore)?
    /// Anonymous usage statistics: a run started or saved (docs/analytics.md).
    let analytics: any AnalyticsTracking
    let spokenText: @Sendable (RunAnnouncementEvent) -> String
    let now: @Sendable () -> Date
    let calendar: Calendar
    let keepAliveTicks: @Sendable (TimeInterval) -> AsyncStream<Void>
    /// L'attente avant une relance de la localisation ; les tests ne dorment pas.
    let restartDelay: @Sendable (TimeInterval) async -> Void

    /// La course en cours dans ce processus.
    var run: ActiveRun?
    /// Vrai pendant un départ ou un rattachement, que les autres appels n'interrompent pas.
    var isTransitioning = false
    var pointTask: Task<Void, Never>?
    var heartRateTask: Task<Void, Never>?
    var keepAliveTask: Task<Void, Never>?
    /// La relance de la localisation en attente, après la fermeture du flux par le système.
    var locationRestartTask: Task<Void, Never>?
    /// La cadence de la tâche de maintien en cours ; `nil` sans course.
    var keepAliveInterval: TimeInterval?
    var previewTask: Task<Void, Never>?
    var previewContinuation: AsyncStream<RunGPSQuality>.Continuation?
    /// Avance à chaque arrêt de l'aperçu : un aperçu qui attendait le démarrage de la localisation sait qu'il a été arrêté.
    var previewGeneration = 0
    var snapshotContinuation: AsyncStream<RunSnapshot>.Continuation?

    /// Points, FC et tops traités depuis la création, pour que les tests attendent leur traitement sans délai arbitraire.
    var handledPointCount = 0
    var handledHeartRateCount = 0
    var handledTickCount = 0
    private var waiters: [(waiter: HandledWaiter, continuation: CheckedContinuation<Void, Never>)] = []

    public init(recorder: any RunWorkoutRecording, location: any RunLocationTracking, announcer: any RunAnnouncing,
                activity: any RunActivityControlling, reminders: any RunReminderScheduling, drafts: any RunDraftStore,
                workouts: any WorkoutRepository, tracks: any RunTrackRepository, profiles: any ProfileRepository,
                preferences: any RunPreferencesStore, spokenText: @escaping @Sendable (RunAnnouncementEvent) -> String,
                now: @escaping @Sendable () -> Date, calendar: Calendar,
                keepAliveTicks: @escaping @Sendable (TimeInterval) -> AsyncStream<Void> = RunSessionService.periodicTicks(every:),
                restartDelay: @escaping @Sendable (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) },
                bestEfforts: (any RunBestEffortStore)? = nil, analytics: any AnalyticsTracking = NoAnalytics()) {
        self.bestEfforts = bestEfforts
        self.analytics = analytics
        self.recorder = recorder
        self.location = location
        self.announcer = announcer
        self.activity = activity
        self.reminders = reminders
        self.drafts = drafts
        self.workouts = workouts
        self.tracks = tracks
        self.profiles = profiles
        self.preferences = preferences
        self.spokenText = spokenText
        self.now = now
        self.calendar = calendar
        self.keepAliveTicks = keepAliveTicks
        self.restartDelay = restartDelay
    }

    /// Un top toutes les `interval` secondes, jusqu'à l'abandon du flux.
    public static func periodicTicks(every interval: TimeInterval) -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(interval))
                    guard !Task.isCancelled else { break }
                    continuation.yield()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Écran de course

    /// Un seul abonné, l'écran de course : un nouvel appel termine le flux précédent. Le flux rend tout de suite l'état courant,
    /// puis un état à chaque point, FC, pause ou reprise ; il se termine avec la course.
    public func snapshots() -> AsyncStream<RunSnapshot> {
        snapshotContinuation?.finish()
        let (stream, continuation) = AsyncStream.makeStream(of: RunSnapshot.self, bufferingPolicy: .bufferingNewest(1))
        snapshotContinuation = continuation
        if let snapshot = current() { continuation.yield(snapshot) }
        return stream
    }

    public func current() -> RunSnapshot? {
        run.map { snapshot(of: $0, at: now()) }
    }

    // MARK: Écran de départ

    /// Écran de départ : démarre la localisation et rend la qualité du signal (`ready` à ≤ 20 m) ; arrêtée par `start` ou
    /// `cancelPreview()`. Avec la localisation refusée, le flux se termine aussitôt. L'aperçu ne garde pas la localisation en
    /// arrière-plan : quitter l'app sur l'écran de départ n'affiche pas la flèche de localisation.
    ///
    /// Un départ ou un rattachement pendant les attentes garde la localisation pour sa course : l'aperçu se termine sans la toucher.
    /// Un arrêt pendant l'attente de l'autorisation (écran fermé) l'emporte : la localisation ne démarre pas après coup.
    public func gpsPreview() async -> AsyncStream<RunGPSQuality> {
        let (stream, continuation) = AsyncStream.makeStream(of: RunGPSQuality.self)
        await stopPreview()
        let generation = previewGeneration
        guard run == nil, !isTransitioning, await authorizeLocation() == .authorized,
              generation == previewGeneration, run == nil, !isTransitioning else {
            continuation.finish()
            return stream
        }
        continuation.yield(.searching)
        previewContinuation = continuation
        let points = await location.start(keepsRunningInBackground: false)
        // Arrêté pendant l'attente (départ, annulation, autre aperçu) : celui qui l'a arrêté a aussi arrêté la localisation.
        // Une course rattachée entre-temps a relancé la sienne, qui ne doit pas être arrêtée.
        guard generation == previewGeneration, run == nil else {
            if generation == previewGeneration { previewContinuation = nil }
            continuation.finish()
            return stream
        }
        previewTask = Task {
            var last = RunGPSQuality.searching
            for await event in points {
                guard case .point(let point) = event else { continue }
                let quality = RunGPSQuality(accuracy: point.horizontalAccuracy)
                guard quality != last else { continue }
                continuation.yield(quality)
                last = quality
            }
            continuation.finish()
        }
        return stream
    }

    public func cancelPreview() async {
        await stopPreview()
    }

    /// Vrai si la localisation est permise, mais seulement approximative : aucun point n'est assez précis pour la distance.
    public func isLocationApproximate() async -> Bool {
        guard await location.authorization() == .authorized else { return false }
        return await location.isAccuracyReduced()
    }

    // MARK: Départ

    public func start(_ launch: RunLaunch) async throws -> RunSnapshot {
        guard run == nil, !isTransitioning else { throw RunSessionError.alreadyRunning }
        isTransitioning = true
        defer { isTransitioning = false }
        guard try await drafts.load() == nil else { throw RunSessionError.alreadyRunning }
        let locationDenied = await authorizeLocation() != .authorized
        let canWriteHealth = await authorizeHealthWrite() == .authorized
        await stopPreview()

        let sessionID = UUID()
        let startedAt = now()
        // Un refus de Santé ou un échec de la séance HealthKit laisse courir sans elle : la course reste enregistrée dans Pulse.
        var heartRates: AsyncStream<Double>?
        if canWriteHealth { heartRates = try? await recorder.start(sessionID: sessionID, at: startedAt) }
        var points: AsyncStream<RunLocationEvent>?
        if !locationDenied { points = await location.start(keepsRunningInBackground: true) }
        let draft = RunDraft(sessionID: sessionID, launch: launch, startedAt: startedAt, locationDenied: locationDenied,
                             updatedAt: startedAt)
        let active = ActiveRun(draft: draft, recordsHealth: heartRates != nil, at: startedAt)
        run = active
        consume(points: points, heartRates: heartRates)

        await activity.start(activityState(of: active, at: startedAt))
        // Un premier brouillon non écrit ne retient pas le départ : la sauvegarde suivante, 10 s plus tard, le réécrit en entier.
        do {
            try await drafts.save(draft)
        } catch {
            logger.failure("Premier brouillon de course non enregistré", error)
        }
        // Pas de rappel d'oubli au départ : il attend le premier point retenu (voir `ActiveRun.watchesForgetting`).
        publish()
        analytics.track(.runStarted(type: launch.runType?.rawValue ?? "free"))
        // Le premier bloc d'un fractionné guidé est dit dès le départ.
        if preferences.announcesKilometres, let progress = active.intervalProgress(at: startedAt) {
            await announcer.announce(spokenText(.interval(progress)))
        }
        return current() ?? snapshot(of: active, at: startedAt)
    }

    // MARK: Pause

    public func pause() async {
        guard var active = run, !active.isPaused else { return }
        let date = now()
        active.draft.pauses.append(RunPause(start: date))
        active.paceCoach.pause()
        active.builder.breakSegment()
        active.refreshSamples()
        active.generation += 1
        active.markDraftWritten(at: date)
        active.lastActivityUpdate = date
        run = active
        if active.recordsHealth { await recorder.pause(at: date) }
        await apply(RunEffects(generation: active.generation, savesDraft: true, updatesActivity: true, reminder: .cancel),
                    for: active.sessionID)
        publish()
    }

    public func resume() async {
        guard var active = run, active.isPaused, let last = active.draft.pauses.indices.last else { return }
        let date = now()
        active.draft.pauses[last].end = date
        active.builder.breakSegment()
        active.refreshSamples()
        active.generation += 1
        // Le déplacement repart de la reprise : l'oubli ne se déclenche jamais juste après.
        active.lastResumeAt = date
        // Le silence du GPS se compte depuis la reprise : en pause, rien n'en est déduit.
        if active.lastSignalAt != nil { active.lastSignalAt = date }
        active.reminderReference = date
        active.markDraftWritten(at: date)
        active.lastActivityUpdate = date
        run = active
        if active.recordsHealth { await recorder.resume(at: date) }
        let reminder: ReminderChange? = active.watchesForgetting ? .schedule(date.addingTimeInterval(Self.forgottenAfter)) : nil
        await apply(RunEffects(generation: active.generation, savesDraft: true, updatesActivity: true, reminder: reminder),
                    for: active.sessionID)
        publish()
    }

    // MARK: Fractionné

    /// « Bloc suivant » : termine maintenant le bloc `index` du fractionné, celui que l'écran affiche, et annonce le suivant. Le
    /// geste est gardé dans le brouillon avec son bloc, pour que le bloc en cours survive à un crash. Sans effet si ce bloc est
    /// déjà fini (l'écran avait une seconde de retard), en pause, pour une course libre ou à l'instant même où le bloc commence.
    public func skipIntervalBlock(index: Int) async {
        let date = now()
        guard var active = run, !active.isPaused, let current = active.intervalProgress(at: date)?.current,
              current.index == index else { return }
        let moving = RunClock.movingSeconds(from: active.draft.startedAt, pauses: active.draft.pauses, at: date)
        guard moving > current.startSeconds else { return }
        active.draft.intervalSkips.append(RunIntervalSkip(blockIndex: index, seconds: moving))
        let events = active.intervalEvents(at: date)
        active.markDraftWritten(at: date)
        active.lastActivityUpdate = date
        run = active
        refreshKeepAlive()
        var effects = RunEffects(generation: active.generation, savesDraft: true, updatesActivity: true)
        if preferences.announcesKilometres { effects.texts = events.map(spokenText) }
        await apply(effects, for: active.sessionID)
        publish()
    }

    // MARK: Oubli

    /// Le dernier déplacement si la course n'a pas bougé depuis 30 min, hors pause ; `nil` sans localisation ou tant qu'aucun
    /// point n'est retenu, le GPS ne disant alors rien du déplacement.
    public func forgottenEnd() async -> Date? {
        guard let active = run, !active.isPaused, active.watchesForgetting else { return nil }
        let reference = active.movementReference
        return now().timeIntervalSince(reference) >= Self.forgottenAfter ? reference : nil
    }
}

extension RunSessionService {
    // MARK: États

    func publish() {
        guard let snapshot = current() else { return }
        snapshotContinuation?.yield(snapshot)
    }

    func endSnapshots() {
        snapshotContinuation?.finish()
        snapshotContinuation = nil
    }

    // MARK: Autorisations

    func authorizeLocation() async -> RunLocationAuthorization {
        let state = await location.authorization()
        return state == .notDetermined ? await location.requestAuthorization() : state
    }

    private func authorizeHealthWrite() async -> HealthWriteAccess {
        let access = await recorder.writeAccess()
        return access == .notDetermined ? await recorder.requestWriteAccess() : access
    }

    /// Arrête l'aperçu. La génération avance même sans aperçu enregistré : un aperçu encore en attente de l'autorisation ne
    /// démarre pas la localisation ensuite.
    func stopPreview() async {
        previewGeneration += 1
        guard previewTask != nil || previewContinuation != nil else { return }
        previewTask?.cancel()
        previewTask = nil
        previewContinuation?.finish()
        previewContinuation = nil
        await location.stop()
    }

    // MARK: Tests

    /// Attend que `points` points, `heartRates` FC et `ticks` tops aient été traités depuis la création du service.
    func waitUntilHandled(points: Int = 0, heartRates: Int = 0, ticks: Int = 0) async {
        let waiter = HandledWaiter(points: points, heartRates: heartRates, ticks: ticks)
        guard !isReached(waiter) else { return }
        await withCheckedContinuation { continuation in
            waiters.append((waiter, continuation))
        }
    }

    private func isReached(_ waiter: HandledWaiter) -> Bool {
        handledPointCount >= waiter.points && handledHeartRateCount >= waiter.heartRates && handledTickCount >= waiter.ticks
    }

    func resumeWaiters() {
        let isReady = { (entry: (waiter: HandledWaiter, continuation: CheckedContinuation<Void, Never>)) in
            self.isReached(entry.waiter)
        }
        let ready = waiters.filter(isReady)
        waiters.removeAll(where: isReady)
        ready.forEach { $0.continuation.resume() }
    }
}

private struct HandledWaiter {
    var points: Int
    var heartRates: Int
    var ticks: Int
}
