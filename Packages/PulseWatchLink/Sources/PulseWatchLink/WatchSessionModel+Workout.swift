import Foundation

/// À qui appartient la séance HealthKit qui tourne sur la montre.
enum WorkoutOwner: Sendable, Equatable {
    case none
    /// Reprise après un plantage, pas encore rattachée : elle n'est adoptée que par une séance qu'elle peut représenter.
    case recovered
    case session(UUID)
}

// La séance HealthKit de la montre (spec V2c §4.5, §5.5 et §5.6) : début quand la montre rejoint la séance, fin enregistrée ou jetée,
// oubli après 3 h sans action, compte rendu à l'iPhone.
//
// Chaque étape qui touche la séance HealthKit (début, fin, oubli, plus de séance) passe par `serially` : une étape ne commence
// qu'après la précédente, et relit l'état à son début. Une séance n'est fermée qu'une fois (`closedWorkoutSessions`), et une séance
// reprise n'est jamais adoptée par défaut (`WorkoutOwner.recovered`).
extension WatchSessionModel {
    /// Au-delà, la montre a rejoint la séance trop tard pour la représenter : elle jette son entraînement à la fin.
    static let lateJoinLimit: TimeInterval = 5 * 60
    /// La montre n'écrit jamais plus de 30 min après l'heure de fin : le rattrapage de l'iPhone, à 1 h, ne peut pas la doubler.
    static let writeWindowAfterEnd: TimeInterval = 30 * 60
    /// Miroir de `ActiveSessionService.forgottenAfter`.
    static let forgottenAfter: TimeInterval = 3 * 60 * 60
    /// Une séance reprise commencée plus tôt que ce délai avant le début de la séance en appartient à une autre (montre plantée
    /// pendant la séance précédente) : elle est jetée, jamais écrite sous l'identifiant de celle-ci.
    static let recoveredTolerance: TimeInterval = 60

    // MARK: - Début

    /// Commence la séance HealthKit une fois par séance, à l'heure où la montre la rejoint (jamais au passé). Santé refusée ou pas
    /// encore demandée : rien, la montre fonctionne sans FC. Une séance HealthKit commencée ou reprise est aussitôt dite à
    /// l'iPhone par une demande d'état : sans geste au poignet (séries validées sur l'iPhone), il ne l'apprendrait jamais et
    /// écrirait lui aussi l'entraînement. La demande part après l'étape, hors de `serially` : l'état qu'elle rapporte peut en
    /// relancer une.
    func beginWorkoutIfNeeded(for session: WatchSessionState) async {
        guard await serially({ await $0.beginNow(for: session.sessionID) }) else { return }
        await requestState()
    }

    /// Vrai si la séance HealthKit vient de commencer, ou si une séance reprise vient d'être adoptée.
    private func beginNow(for id: UUID) async -> Bool {
        guard healthAuthorization == .authorized, !closedWorkoutSessions.contains(id), workoutOwner != .session(id),
              let session = state, session.sessionID == id, session.ending == nil
        else { return false }
        switch workoutOwner {
        case let .session(other):
            // Séance HealthKit d'une autre séance, remplacée : jetée, l'iPhone écrira lui-même.
            closedWorkoutSessions.insert(other)
            workoutOwner = .none
            stopHeartRate()
            await workout.discard()
            await link.transfer(Self.discardedReport(other))
        case .recovered:
            if await claimRecovered(for: id, startedAt: session.startedAt) != nil {
                startHeartRate()
                return true
            }
        case .none:
            break
        }
        guard state?.sessionID == id, state?.ending == nil else { return false }
        workoutOwner = .session(id)
        do {
            try await workout.begin(at: now())
        } catch {
            workoutOwner = .none
            return false  // la montre reste une télécommande, sans FC
        }
        startHeartRate()
        return true
    }

    // MARK: - Fin

    /// Fin reçue de l'iPhone : enregistrée si la montre a mesuré toute la séance et qu'il est encore temps, sinon jetée. Puis le compte
    /// rendu, l'écran « Séance terminée » et l'écran d'attente.
    func end(_ session: WatchSessionState, wasShowing: Bool) async {
        cancelTimers()
        let reported = await serially { await $0.closeForEnding(session) }
        guard state?.sessionID == session.sessionID else { return }  // une autre séance est arrivée entre-temps
        // Fin d'une séance jamais montrée ni mesurée (contexte rejoué au lancement) : directement l'écran d'attente.
        guard reported || wasShowing else { return showIdle() }
        screen = .ended
        endedTask?.cancel()
        endedTask = Task { [weak self, sleep] in
            do { try await sleep(Self.endedDisplay) } catch { return }
            guard !Task.isCancelled, let self, self.state?.sessionID == session.sessionID else { return }
            self.endedTask = nil
            self.showIdle()
        }
    }

    /// Vrai si la séance HealthKit de cette séance a été fermée, et son compte rendu envoyé.
    ///
    /// Une séance terminée sans séance HealthKit à fermer (déjà jetée par l'oubli, arrêtée par le système, montre relancée sans
    /// reprise) reçoit quand même un compte rendu « jeté », tant que la montre aurait pu écrire : l'iPhone a pu lui passer
    /// l'écriture (il a vu sa séance HealthKit commencer), et l'attendrait sinon jusqu'au rattrapage. Un compte rendu envoyé avant
    /// la fin (oubli) ne compte pas : l'iPhone l'ignore tant que la séance n'est pas enregistrée. Sans effet sur l'iPhone quand il
    /// a déjà écrit.
    private func closeForEnding(_ session: WatchSessionState) async -> Bool {
        let id = session.sessionID
        guard !reportedEndings.contains(id) else { return false }
        if closedWorkoutSessions.insert(id).inserted, let beganAt = await claim(id, startedAt: session.startedAt) {
            let report = await closeWorkout(of: session, beganAt: beganAt)
            stopHeartRate()
            reportedEndings.insert(id)
            await link.transfer(report)
            return true
        }
        if case let .finished(endedAt) = session.ending, now().timeIntervalSince(endedAt) <= Self.writeWindowAfterEnd {
            reportedEndings.insert(id)
            await link.transfer(Self.discardedReport(id))
        }
        return false
    }

    private func closeWorkout(of session: WatchSessionState, beganAt: Date) async -> WatchWorkoutReport {
        guard case let .finished(endedAt) = session.ending,
              beganAt.timeIntervalSince(session.startedAt) <= Self.lateJoinLimit,
              now().timeIntervalSince(endedAt) <= Self.writeWindowAfterEnd
        else {
            await workout.discard()
            return Self.discardedReport(session.sessionID)
        }
        do {
            let result = try await workout.finish(sessionID: session.sessionID, endedAt: endedAt)
            return WatchWorkoutReport(
                sessionID: session.sessionID, outcome: .saved(workoutID: result.workoutID), averageHeartRate: result.average,
                maxHeartRate: result.max
            )
        } catch {
            await workout.discard()
            return Self.discardedReport(session.sessionID)
        }
    }

    // MARK: - Oubli

    func forgottenDeadline(of session: WatchSessionState) -> Date {
        session.lastActionAt.addingTimeInterval(Self.forgottenAfter)
    }

    /// Reprogrammé à chaque état : l'échéance suit la dernière action.
    func scheduleForget(_ session: WatchSessionState) {
        forgetTask?.cancel()
        let deadline = forgottenDeadline(of: session)
        forgetTask = Task { [weak self, sleep, now] in
            do { try await sleep(.seconds(deadline.timeIntervalSince(now()))) } catch { return }
            guard !Task.isCancelled, let self, self.state == session else { return }
            self.forgetTask = nil
            await self.forget(session)
        }
    }

    /// Séance oubliée (§4.5) : la montre jette sa séance HealthKit pour épargner la batterie, l'écriture revient à l'iPhone. Elle
    /// affiche « Séance en attente sur l'iPhone » jusqu'au prochain état ; si la séance revient, c'est sans séance HealthKit.
    func forget(_ session: WatchSessionState) async {
        cancelTimers()
        await serially { model in
            guard model.closedWorkoutSessions.insert(session.sessionID).inserted,
                  await model.claim(session.sessionID, startedAt: session.startedAt) != nil else { return }
            await model.workout.discard()
            model.stopHeartRate()
            await model.link.transfer(Self.discardedReport(session.sessionID))
        }
        guard state?.sessionID == session.sessionID, state?.revision == session.revision else { return }
        state = nil
        clearEdits()
        screen = .waitingOnPhone
    }

    // MARK: - Sans séance

    /// L'iPhone n'a plus de séance : une séance HealthKit encore ouverte est jetée, l'iPhone écrira lui-même. Ignoré pendant une fin :
    /// l'iPhone n'envoie que l'état final, mais une demande d'état peut répondre « aucune séance » juste après ; la fin garde la main
    /// sur la séance HealthKit et sur l'écran.
    func clearWithoutSession() async {
        guard state?.ending == nil else { return }
        cancelTimers()
        let shown = state
        showIdle()  // en attente sur l'iPhone ou non : l'écran d'attente simple
        await serially { model in
            // La séance HealthKit appartient à sa séance, sinon (reprise) peut-être à celle qui était affichée.
            var owner = shown?.sessionID
            if case let .session(id) = model.workoutOwner { owner = id }
            guard let owner else { return await model.discardUnclaimed() }
            guard model.closedWorkoutSessions.insert(owner).inserted else { return }
            let startedAt = shown?.sessionID == owner ? shown?.startedAt : nil
            guard await model.claim(owner, startedAt: startedAt) != nil else { return }
            await model.workout.discard()
            model.stopHeartRate()
            await model.link.transfer(Self.discardedReport(owner))
        }
    }

    // MARK: - Propriété de la séance HealthKit

    /// Retire à la séance `id` sa séance HealthKit pour la fermer, et rend sa date de début ; nil si elle ne lui appartient pas ou ne
    /// tourne plus. `startedAt` : début de la séance, pour juger une séance reprise (nil : inconnu, la reprise est jetée). Ne
    /// s'appelle que dans une étape de `serially`.
    private func claim(_ id: UUID, startedAt: Date?) async -> Date? {
        switch workoutOwner {
        case .session(id):
            workoutOwner = .none
            guard case let .running(beganAt) = await workout.status else { stopHeartRate(); return nil }
            return beganAt
        case .recovered:
            let beganAt = await claimRecovered(for: id, startedAt: startedAt)
            workoutOwner = .none
            return beganAt
        case .session, .none:
            return nil
        }
    }

    /// Adopte une séance reprise si elle a pu mesurer la séance `id` ; sinon la jette, sans compte rendu (sa séance est inconnue).
    private func claimRecovered(for id: UUID, startedAt: Date?) async -> Date? {
        workoutOwner = .none
        guard case let .running(beganAt) = await workout.status else { stopHeartRate(); return nil }
        guard let startedAt, beganAt >= startedAt.addingTimeInterval(-Self.recoveredTolerance) else {
            stopHeartRate()
            await workout.discard()
            return nil
        }
        workoutOwner = .session(id)
        return beganAt
    }

    /// Une séance reprise sans séance connue : jetée.
    private func discardUnclaimed() async {
        guard workoutOwner == .recovered else { return stopHeartRate() }
        workoutOwner = .none
        stopHeartRate()
        if case .running = await workout.status { await workout.discard() }
    }

    /// Exécute `step` après les étapes précédentes de la séance HealthKit.
    @discardableResult
    func serially<T: Sendable>(_ step: @escaping @MainActor @Sendable (WatchSessionModel) async -> T) async -> T {
        let previous = workoutChain
        let task = Task { [self] in
            await previous?.value
            return await step(self)
        }
        workoutChain = Task { _ = await task.value }
        return await task.value
    }

    // MARK: - FC

    func startHeartRate() {
        guard heartRateTask == nil else { return }
        heartRateTask = Task { [weak self, workout] in
            for await bpm in await workout.heartRates() {
                guard !Task.isCancelled else { return }
                self?.heartRate = bpm
            }
            // La séance HealthKit s'est arrêtée d'elle-même (le système l'a fermée) : plus de FC à montrer, et la suivante
            // pourra relancer la lecture.
            guard !Task.isCancelled else { return }
            self?.heartRate = nil
            self?.heartRateTask = nil
        }
    }

    func stopHeartRate() {
        heartRateTask?.cancel()
        heartRateTask = nil
        heartRate = nil
    }

    // MARK: - Briques

    private func showIdle() {
        state = nil
        clearEdits()
        screen = .idle
    }

    private func cancelTimers() {
        restTask?.cancel()
        restTask = nil
        forgetTask?.cancel()
        forgetTask = nil
    }

    static func discardedReport(_ sessionID: UUID) -> WatchWorkoutReport {
        WatchWorkoutReport(sessionID: sessionID, outcome: .discarded, averageHeartRate: nil, maxHeartRate: nil)
    }
}
