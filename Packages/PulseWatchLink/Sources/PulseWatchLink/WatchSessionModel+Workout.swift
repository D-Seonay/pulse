import Foundation

// La séance HealthKit de la montre (spec V2c §4.5, §5.5 et §5.6) : début quand la montre rejoint la séance, fin enregistrée ou jetée,
// oubli après 3 h sans action, compte rendu à l'iPhone.
extension WatchSessionModel {
    /// Au-delà, la montre a rejoint la séance trop tard pour la représenter : elle jette son entraînement à la fin.
    static let lateJoinLimit: TimeInterval = 5 * 60
    /// La montre n'écrit jamais plus de 30 min après l'heure de fin : le rattrapage de l'iPhone, à 1 h, ne peut pas la doubler.
    static let writeWindowAfterEnd: TimeInterval = 30 * 60
    /// Miroir de `ActiveSessionService.forgottenAfter`.
    static let forgottenAfter: TimeInterval = 3 * 60 * 60

    // MARK: - Début

    /// Commence la séance HealthKit une fois par séance, à l'heure où la montre la rejoint (jamais au passé). Santé refusée ou pas
    /// encore demandée : rien, la montre fonctionne sans FC.
    func beginWorkoutIfNeeded(for session: WatchSessionState) async {
        guard healthAuthorization == .authorized, !discardedWorkoutSessions.contains(session.sessionID) else { return }
        let previousOwner = workoutSessionID
        guard previousOwner != session.sessionID else { return }
        workoutSessionID = session.sessionID  // avant toute attente : un second état ne recommence pas
        if case .running = await workout.status {
            // Séance reprise après un plantage, pas encore rattachée : c'est celle-ci.
            guard let previousOwner else { return startHeartRate() }
            // Séance HealthKit d'une autre séance, remplacée : jetée, l'iPhone écrira lui-même.
            discardedWorkoutSessions.insert(previousOwner)
            stopHeartRate()
            await workout.discard()
            await link.transfer(Self.discardedReport(previousOwner))
        }
        do {
            try await workout.begin(at: now())
        } catch {
            return  // la montre reste une télécommande, sans FC
        }
        // Une fin ou une autre séance arrivée pendant le début : la séance qui vient de commencer n'a plus de raison d'être.
        guard workoutSessionID == session.sessionID, state?.sessionID == session.sessionID, state?.ending == nil else {
            return await workout.discard()
        }
        startHeartRate()
    }

    // MARK: - Fin

    /// Fin reçue de l'iPhone : enregistrée si la montre a mesuré toute la séance et qu'il est encore temps, sinon jetée. Puis le compte
    /// rendu, l'écran « Séance terminée » et l'écran d'attente.
    func end(_ session: WatchSessionState, wasShowing: Bool) async {
        cancelTimers()
        let owner = workoutSessionID
        workoutSessionID = nil
        var report: WatchWorkoutReport?
        if case let .running(beganAt) = await workout.status, owner == nil || owner == session.sessionID {
            report = await closeWorkout(of: session, beganAt: beganAt)
        }
        stopHeartRate()
        if let report { await link.transfer(report) }
        guard state?.sessionID == session.sessionID else { return }  // une autre séance est arrivée entre-temps
        // Fin d'une séance jamais montrée ni mesurée (contexte rejoué au lancement) : directement l'écran d'attente.
        guard report != nil || wasShowing else { return showIdle() }
        screen = .ended
        endedTask = Task { [weak self, sleep] in
            do { try await sleep(Self.endedDisplay) } catch { return }
            guard !Task.isCancelled, let self, self.state?.sessionID == session.sessionID else { return }
            self.endedTask = nil
            self.showIdle()
        }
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
        workoutSessionID = nil
        discardedWorkoutSessions.insert(session.sessionID)
        if case .running = await workout.status {
            await workout.discard()
            await link.transfer(Self.discardedReport(session.sessionID))
        }
        stopHeartRate()
        guard state?.sessionID == session.sessionID, state?.revision == session.revision else { return }
        state = nil
        clearEdits()
        screen = .waitingOnPhone
    }

    // MARK: - Sans séance

    /// L'iPhone n'a plus de séance : une séance HealthKit encore ouverte est jetée, l'iPhone écrira lui-même.
    func clearWithoutSession() async {
        guard endedTask == nil else { return }  // « Séance terminée » reste affichée quelques secondes
        cancelTimers()
        let owner = workoutSessionID ?? state?.sessionID
        workoutSessionID = nil
        if let owner { discardedWorkoutSessions.insert(owner) }
        showIdle()  // en attente sur l'iPhone ou non : l'écran d'attente simple
        guard case .running = await workout.status else { return stopHeartRate() }
        await workout.discard()
        stopHeartRate()
        if let owner { await link.transfer(Self.discardedReport(owner)) }
    }

    // MARK: - FC

    func startHeartRate() {
        guard heartRateTask == nil else { return }
        heartRateTask = Task { [weak self, workout] in
            for await bpm in await workout.heartRates() {
                guard !Task.isCancelled else { return }
                self?.heartRate = bpm
            }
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
