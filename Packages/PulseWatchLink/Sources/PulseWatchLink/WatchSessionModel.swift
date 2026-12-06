import Foundation
import Observation

/// L'écran que la montre affiche (spec V2c §4.3). `waitingOnPhone` : séance oubliée, « Séance en attente sur l'iPhone » (§4.5),
/// jusqu'au prochain état.
public enum WatchScreen: Sendable, Equatable {
    case idle, healthPermission, set, rest, allDone, ended, waitingOnPhone
}

/// La machine d'état de l'app montre (spec V2c §4.2 à §4.5, §5.3 à §5.5). Elle reçoit l'état de l'iPhone, envoie les commandes,
/// vibre à la fin du repos et ouvre puis ferme la séance HealthKit. Elle ne connaît que ses ports : la cible PulseWatch y branche
/// WatchConnectivity et HealthKit, et dessine ses vues à partir d'elle. Les règles de la séance HealthKit sont dans
/// `WatchSessionModel+Workout.swift`.
@MainActor @Observable
public final class WatchSessionModel {
    /// Sans réponse dans ce délai, la commande n'est pas partie (§5.3).
    static let replyTimeout: Duration = .seconds(5)
    /// Durée de l'écran « Séance terminée » avant l'écran d'attente (§4.3).
    static let endedDisplay: Duration = .seconds(3)

    public internal(set) var state: WatchSessionState?
    public internal(set) var screen: WatchScreen = .idle
    public internal(set) var isReachable = false
    public internal(set) var isSending = false
    /// « Non envoyé », « Mets Pulse à jour sur tes deux appareils ».
    public internal(set) var lastError: String?
    public internal(set) var heartRate: Double?
    /// Santé refusée : la montre reste une télécommande, sans FC (§4.1) ; l'écran le dit en une ligne.
    public internal(set) var healthAuthorization: WatchHealthAuthorization = .notDetermined
    public var editedWeightKg: Double?
    public var editedReps: Int?
    public var editedDurationSeconds: Int?
    public var focusedField: WatchValueField?

    @ObservationIgnored let link: any WatchPhoneLink
    @ObservationIgnored let workout: any WatchWorkoutRunning
    @ObservationIgnored let haptics: any WatchHaptics
    @ObservationIgnored let announcer: any WatchAnnouncing
    /// Les suppressions d'entraînements demandées par l'iPhone et pas encore faites.
    @ObservationIgnored let deletions: any WatchDeletionStore
    @ObservationIgnored let now: @Sendable () -> Date
    @ObservationIgnored let sleep: @Sendable (Duration) async throws -> Void

    /// Dernier état accepté, gardé après la fin ou l'oubli : un état rejoué (contexte d'application relivré) reste ignoré.
    @ObservationIgnored var lastSeen: (sessionID: UUID, revision: Date)?
    @ObservationIgnored var authorizationLoaded = false
    /// À qui appartient la séance HealthKit en cours.
    @ObservationIgnored var workoutOwner: WorkoutOwner = .none
    /// Les séances dont la séance HealthKit est fermée ou en cours de fermeture (fin, oubli, remplacement, plus de séance) : jamais
    /// fermée deux fois, jamais recommencée.
    @ObservationIgnored var closedWorkoutSessions: Set<UUID> = []
    /// Les séances dont la fin a reçu son compte rendu (`closeForEnding`) : un seul par fin, même rejouée.
    @ObservationIgnored var reportedEndings: Set<UUID> = []
    /// Les étapes de la séance HealthKit (début, fermeture) passent l'une après l'autre : aucune ne s'intercale dans une autre.
    @ObservationIgnored var workoutChain: Task<Void, Never>?
    /// Le repos dont la fin a déjà vibré.
    @ObservationIgnored var endedRest: WatchRest?
    @ObservationIgnored var restTask: Task<Void, Never>?
    @ObservationIgnored var forgetTask: Task<Void, Never>?
    @ObservationIgnored var endedTask: Task<Void, Never>?
    @ObservationIgnored var heartRateTask: Task<Void, Never>?

    public init(
        link: any WatchPhoneLink, workout: any WatchWorkoutRunning, haptics: any WatchHaptics, announcer: any WatchAnnouncing,
        deletions: any WatchDeletionStore = InMemoryWatchDeletionStore(), now: @escaping @Sendable () -> Date,
        sleep: @escaping @Sendable (Duration) async throws -> Void
    ) {
        self.link = link
        self.workout = workout
        self.haptics = haptics
        self.announcer = announcer
        self.deletions = deletions
        self.now = now
        self.sleep = sleep
    }

    /// Joignable, pas d'envoi en cours, séance en cours. Hors de portée, aucune commande n'est mise en file (§4.4).
    public var canSendCommands: Bool {
        isReachable && !isSending && state != nil && state?.ending == nil
    }

    // MARK: - Entrées

    /// Contexte d'application ou message de l'iPhone.
    public func receive(_ decoded: WatchCodec.Decoded) async {
        switch decoded {
        case let .message(message):
            if lastError == WatchSessionText.updateBothApps { lastError = nil }
            switch message {
            case let .state(state): await apply(state)
            case let .deleteWorkout(id):
                deletions.add(id)
                await deletePendingWorkouts()
            case .requestState, .command, .workoutReport: break  // messages de la montre vers l'iPhone
            }
        case .unsupportedVersion:
            lastError = WatchSessionText.updateBothApps
        case .unreadable:
            break
        }
    }

    /// Au retour du lien, la montre redemande l'état et remplace le sien (§4.4). Sa perte pendant une séance est annoncée
    /// (« iPhone injoignable », §7), en plus de la ligne affichée.
    public func reachabilityChanged(_ reachable: Bool) async {
        let wasReachable = isReachable
        isReachable = reachable
        if reachable, !wasReachable { await requestState() }
        if !reachable, wasReachable, let state, state.ending == nil {
            await announcer.announce(WatchSessionText.unreachable)
        }
    }

    /// Ouverture, configuration d'entraînement envoyée par l'iPhone ou reprise après un plantage. Les suppressions restées en
    /// attente sont retentées après la demande d'état.
    public func launched() async {
        await loadAuthorizationIfNeeded()
        if await workout.recover(), workoutOwner == .none {
            workoutOwner = .recovered
            startHeartRate()
        }
        isReachable = await link.isReachable
        updateScreen()
        // Tenté même hors de portée : `isReachable` n'est qu'un indice, l'échec passe par le délai de réponse.
        await requestState()
        await deletePendingWorkouts()
    }

    /// Supprime les entraînements que l'iPhone a demandé de supprimer ; ce que HealthKit refuse (montre verrouillée) reste en
    /// attente, pour le prochain lancement ou le retour au premier plan. Deux passes en même temps ne gênent pas : une
    /// suppression déjà faite ne trouve plus rien.
    public func deletePendingWorkouts() async {
        for id in deletions.all() {
            guard await workout.deleteWorkout(id: id) else { continue }
            deletions.remove(id)
        }
    }

    /// La demande système d'autorisation Santé, lancée depuis l'écran d'explication.
    public func requestHealthAuthorization() async {
        healthAuthorization = await workout.requestAuthorization()
        authorizationLoaded = true
        updateScreen()
        if let state, state.ending == nil { await beginWorkoutIfNeeded(for: state) }
    }

    // MARK: - Commandes

    /// Envoie la série avec les valeurs affichées (modifiées, sinon celles de l'iPhone). Refusée tant qu'une valeur manque.
    /// Vibration et annonce « Série validée » (§7) seulement si la réponse montre la série cochée : la séance continue et sa série
    /// en cours n'est plus celle-là. Une réponse ancienne (ignorée) ou qui n'a rien coché reste silencieuse.
    public func validate() async {
        guard canSendCommands, let session = state, let set = session.current else { return }
        let weight = editedWeightKg ?? set.weightKg
        let reps = editedReps ?? set.reps
        let duration = editedDurationSeconds ?? set.durationSeconds
        guard WatchCrownStepper.canValidate(weightKg: weight, reps: reps, durationSeconds: duration, in: set) else { return }
        let command = WatchCommand.validate(setID: set.setID, weightKg: weight, reps: reps, durationSeconds: duration)
        guard await send(command), state?.sessionID == session.sessionID, state?.current?.setID != set.setID else { return }
        await haptics.validated()
        await announcer.announce(WatchSessionText.setValidated)
    }

    public func restMinus30() async {
        guard canSendCommands, let rest = state?.rest else { return }
        await send(.restMinus30(restStartedAt: rest.startedAt))
    }

    public func restPlus30() async {
        guard canSendCommands, let rest = state?.rest else { return }
        await send(.restPlus30(restStartedAt: rest.startedAt))
    }

    public func skipRest() async {
        guard canSendCommands, let rest = state?.rest else { return }
        await send(.skipRest(restStartedAt: rest.startedAt))
    }

    /// Change la valeur sélectionnée, dans l'unité affichée ; une valeur manquante part de la dernière série validée.
    public func crown(steps: Int) async {
        guard let field = focusedField, let state, let set = state.current else { return }
        switch field {
        case .weight:
            editedWeightKg = WatchCrownStepper.step(.weight, from: editedWeightKg ?? set.weightKg, steps: steps, in: set,
                                                    unit: state.weightUnit)
        case .reps:
            let reps = editedReps ?? set.reps
            editedReps = Int(WatchCrownStepper.step(.reps, from: reps.map(Double.init), steps: steps, in: set))
        case .duration:
            let duration = editedDurationSeconds ?? set.durationSeconds
            editedDurationSeconds = Int(WatchCrownStepper.step(.duration, from: duration.map(Double.init), steps: steps, in: set))
        }
    }

    /// Envoie une commande et attend la réponse sous 5 s ; sinon « Non envoyé », l'état reste celui qu'on avait.
    /// `isSending` passe à vrai avant toute attente : un second appui pendant l'envoi est refusé par `canSendCommands`.
    @discardableResult
    private func send(_ command: WatchCommand) async -> Bool {
        isSending = true
        lastError = nil
        defer { isSending = false }
        let status = await workout.status
        do {
            let reply = try await link.send(.command(command, workout: status), timeout: Self.replyTimeout)
            if case let .state(state) = reply { await apply(state) }
            return true
        } catch {
            // Une réponse d'une autre version a déjà demandé la mise à jour des deux apps : ce message reste.
            if lastError != WatchSessionText.updateBothApps { lastError = WatchSessionText.notSent }
            return false
        }
    }

    /// Demande l'état à l'iPhone, avec la situation HealthKit. Un échec ne s'affiche pas : ce n'est pas un geste de l'utilisateur.
    func requestState() async {
        let status = await workout.status
        guard let reply = try? await link.send(.requestState(workout: status), timeout: Self.replyTimeout) else { return }
        if case let .state(state) = reply { await apply(state) }
    }

    // MARK: - États

    /// Un état d'une autre séance remplace l'actuel ; pour la même séance, un état qui n'est pas plus récent est ignoré.
    func apply(_ new: WatchSessionState?) async {
        await loadAuthorizationIfNeeded()
        guard let new else { return await clearWithoutSession() }
        if let lastSeen, lastSeen.sessionID == new.sessionID, new.revision <= lastSeen.revision { return }
        let previous = state
        lastSeen = (new.sessionID, new.revision)
        endedTask?.cancel()
        endedTask = nil
        if previous?.sessionID != new.sessionID || previous?.current?.setID != new.current?.setID { clearEdits() }
        state = new
        if new.ending != nil { return await end(new, wasShowing: previous?.sessionID == new.sessionID) }
        if now() >= forgottenDeadline(of: new) { return await forget(new) }
        if previous?.rest != new.rest { scheduleRestEnd(new.rest) }
        scheduleForget(new)
        updateScreen()
        await beginWorkoutIfNeeded(for: new)
    }

    func updateScreen() {
        guard let state else {
            if screen != .waitingOnPhone { screen = .idle }  // « Séance en attente sur l'iPhone » reste jusqu'au prochain état
            return
        }
        guard state.ending == nil else { return }  // l'écran de fin est réglé par `end`
        if healthAuthorization == .notDetermined {
            screen = .healthPermission
        } else if state.current == nil {
            screen = .allDone
        } else if let rest = state.rest, rest != endedRest, rest.endsAt > now() {
            screen = .rest
        } else {
            screen = .set
        }
    }

    func clearEdits() {
        editedWeightKg = nil
        editedReps = nil
        editedDurationSeconds = nil
        focusedField = nil
    }

    private func loadAuthorizationIfNeeded() async {
        guard !authorizationLoaded else { return }
        authorizationLoaded = true
        healthAuthorization = await workout.authorization()
    }

    // MARK: - Fin du repos

    /// Programme la vibration sur `endsAt`, jamais avec un compteur (§5.4) ; un repos changé annule la précédente.
    private func scheduleRestEnd(_ rest: WatchRest?) {
        restTask?.cancel()
        restTask = nil
        guard let rest, rest.endsAt > now() else { return }
        restTask = Task { [weak self, sleep, now] in
            do { try await sleep(.seconds(rest.endsAt.timeIntervalSince(now()))) } catch { return }
            guard !Task.isCancelled else { return }
            await self?.restEnded(rest)
        }
    }

    /// Vibration distincte, annonce « Repos terminé » suivie de la série suivante, puis l'écran de série.
    private func restEnded(_ rest: WatchRest) async {
        guard state?.rest == rest, state?.ending == nil else { return }
        restTask = nil
        endedRest = rest
        await haptics.restEnded()
        await announcer.announce(WatchSessionText.restEndedAnnouncement(nextSet: rest.nextSet))
        updateScreen()
    }
}
