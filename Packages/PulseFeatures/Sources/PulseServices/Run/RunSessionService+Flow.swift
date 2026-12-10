import Foundation
import PulseDomain

/// Les flux de la course en cours (points, FC, tops de maintien) et les effets qu'ils déclenchent hors de l'acteur.
extension RunSessionService {
    // MARK: Flux

    func consume(points: AsyncStream<RunLocationEvent>?, heartRates: AsyncStream<Double>?) {
        if let points { consume(points, for: run?.sessionID) }
        if let heartRates {
            heartRateTask = Task { [weak self] in
                for await bpm in heartRates { await self?.handle(heartRate: bpm) }
            }
        }
        // Sans point ni FC (localisation refusée, pas de signal), le brouillon reste daté au fil du temps : une course
        // interrompue garde ainsi sa durée.
        keepAliveInterval = nil
        refreshKeepAlive()
    }

    /// Suit le flux de localisation de la course `sessionID`, au départ comme après une relance.
    func consume(_ points: AsyncStream<RunLocationEvent>, for sessionID: UUID?) {
        pointTask = Task { [weak self] in
            for await event in points { await self?.handle(event) }
            // Un arrêt demandé (fin, abandon) annule la tâche avant de fermer le flux ; sinon, c'est le système.
            if !Task.isCancelled { await self?.handlePointsEnded(for: sessionID) }
        }
    }

    /// Un top par seconde tant qu'un fractionné guidé n'est pas terminé, pour changer de bloc à l'heure ; toutes les 10 s sinon.
    /// La tâche de maintien ne repart que si la cadence change.
    func refreshKeepAlive() {
        guard let active = run else { return }
        let interval = active.isRunningIntervals ? Self.intervalTick : Self.draftInterval
        guard interval != keepAliveInterval else { return }
        keepAliveTask?.cancel()
        keepAliveInterval = interval
        let ticks = keepAliveTicks(interval)
        keepAliveTask = Task { [weak self] in
            for await _ in ticks { await self?.handleTick() }
        }
    }

    func stopConsuming() {
        pointTask?.cancel()
        pointTask = nil
        heartRateTask?.cancel()
        heartRateTask = nil
        keepAliveTask?.cancel()
        keepAliveTask = nil
        keepAliveInterval = nil
        locationRestartTask?.cancel()
        locationRestartTask = nil
    }

    func handle(_ event: RunLocationEvent) async {
        switch event {
        case .point(let point): await handle(point)
        case .stationary, .unavailable:
            // Compté traité une fois la Live Activity remise à jour.
            defer {
                handledPointCount += 1
                resumeWaiters()
            }
            if let effects = handleLocationState(event), let sessionID = run?.sessionID { await apply(effects, for: sessionID) }
        }
    }

    /// Un état sans point. « Immobile » suspend le compte du silence jusqu'au prochain point, et l'entrée dans cet état remet la
    /// Live Activity à jour, avec sa péremption éloignée, avant que le système ne suspende l'app (#291). « Indisponible » est une
    /// perte de signal dite par le système : l'état repasse en recherche tout de suite.
    private func handleLocationState(_ event: RunLocationEvent) -> RunEffects? {
        guard var active = run else { return nil }
        let becomesStationary = event == .stationary && !active.isStationary
        active.isStationary = event == .stationary
        let lostSignal = event == .unavailable && active.gps != .searching
        if lostSignal {
            active.gps = .searching
            logger.notice("Course : position indisponible, retour en recherche du signal")
        }
        var effects: RunEffects?
        if becomesStationary, !active.isPaused {
            active.lastActivityUpdate = now()
            effects = RunEffects(generation: active.generation, updatesActivity: true)
        }
        run = active
        if lostSignal { publish() }
        return effects
    }

    func handle(_ point: RunTrackPoint) async {
        defer {
            handledPointCount += 1
            resumeWaiters()
        }
        // La course sort de `run` le temps des calculs : le tableau des points n'est pas recopié à chaque point.
        guard var active = run else { return }
        run = nil
        let date = now()
        active.draft.points.append(point)
        active.gps = RunGPSQuality(accuracy: point.horizontalAccuracy)
        active.hadFix = true
        active.lastSignalAt = date
        active.isStationary = false
        active.locationRestarts = 0
        active.positionUnavailable = false
        let wasWatching = active.watchesForgetting
        let kilometer = active.builder.add(point, isPaused: active.isPaused)
        active.refreshSamples()
        var effects = RunEffects(generation: active.generation)
        if !active.isPaused {
            // Le changement de bloc passe avant le km : c'est lui qui dit quoi faire maintenant.
            let blocks = active.intervalEvents(at: date)
            var events = blocks + active.announcementEvents(kilometer: kilometer, at: point.timestamp)
            // L'allure hors cible ne se dit que quand rien d'autre n'est à dire, et seulement avec les annonces vocales.
            if events.isEmpty, preferences.announcesKilometres { events = active.paceEvents(at: date) }
            if preferences.announcesKilometres { effects.texts = events.map(spokenText) }
            if !blocks.isEmpty { effects.updatesActivity = true }
            let reference = active.movementReference
            // Le premier point retenu ouvre la surveillance de l'oubli ; ensuite, chaque déplacement assez neuf la repousse.
            if active.watchesForgetting,
               !wasWatching || reference.timeIntervalSince(active.reminderReference) > Self.reminderStep {
                active.reminderReference = reference
                effects.reminder = .schedule(reference.addingTimeInterval(Self.forgottenAfter))
            }
        }
        if date.timeIntervalSince(active.lastDraftWrite) >= Self.draftInterval {
            active.markDraftWritten(at: date)
            effects.savesDraft = true
        }
        if effects.updatesActivity || kilometer != nil || date.timeIntervalSince(active.lastActivityUpdate) >= Self.activityInterval {
            active.lastActivityUpdate = date
            effects.updatesActivity = true
        }
        run = active
        refreshKeepAlive()
        await apply(effects, for: active.sessionID)
        publish()
    }

    func handle(heartRate bpm: Double) async {
        defer {
            handledHeartRateCount += 1
            resumeWaiters()
        }
        guard var active = run else { return }
        run = nil
        active.heartRate = bpm
        active.draft.heartRates.append(bpm)
        let date = now()
        let savesDraft = date.timeIntervalSince(active.lastDraftWrite) >= Self.draftInterval
        if savesDraft { active.markDraftWritten(at: date) }
        run = active
        await apply(RunEffects(generation: active.generation, savesDraft: savesDraft), for: active.sessionID)
        publish()
    }

    /// Le flux de localisation s'est terminé sans qu'un arrêt ait été demandé (localisation coupée dans les réglages, erreur du
    /// système) : c'est journalisé, la course encore en cours repasse en recherche du signal, et le suivi est relancé après une
    /// attente (`locationRestartDelays`). Les relances épuisées, la course continue au temps et l'écran le dit, sans promettre
    /// le retour de la distance. Un point reçu remet le compte des relances à zéro.
    func handlePointsEnded(for sessionID: UUID?) {
        guard var active = run, active.sessionID == sessionID else { return }
        logger.error("Course : flux de localisation terminé avant la fin de la course")
        active.isStationary = false
        active.gps = .searching
        let attempt = active.locationRestarts
        let delay = attempt < Self.locationRestartDelays.count ? Self.locationRestartDelays[attempt] : nil
        active.locationRestarts += 1
        if delay == nil {
            active.positionUnavailable = true
            logger.error("Course : localisation non relancée, la course continue au temps")
        }
        run = active
        publish()
        guard let delay else { return }
        locationRestartTask = Task { [weak self] in
            guard let self else { return }
            await self.restartDelay(delay)
            if !Task.isCancelled { await self.restartLocation(for: sessionID) }
        }
    }

    /// Relance le suivi de la course `sessionID` si elle est toujours en cours. Une course terminée pendant le démarrage a
    /// déjà arrêté la localisation avant lui : elle est arrêtée de nouveau, sauf si une autre course l'a prise.
    private func restartLocation(for sessionID: UUID?) async {
        guard isCurrentRun(sessionID) else { return }
        let points = await location.start(keepsRunningInBackground: true)
        guard isCurrentRun(sessionID), !Task.isCancelled else {
            if run == nil, !isTransitioning { await location.stop() }
            return
        }
        consume(points, for: sessionID)
    }

    private func isCurrentRun(_ sessionID: UUID?) -> Bool {
        guard let sessionID else { return false }
        return isCurrent(sessionID)
    }

    /// Le top de maintien, sans effet en pause. Sans point depuis `signalLostAfter`, et si le système ne dit pas l'appareil
    /// immobile, le signal repasse en recherche et l'écran le dit. Le brouillon est réécrit si 10 s ont passé depuis la
    /// dernière écriture (en pause, il est figé depuis la pause), et la Live Activity est remise à jour si 15 s ont passé sans
    /// point : sa péremption glisse tant que la course tourne, immobile ou non. Un fractionné guidé qui change de bloc
    /// l'annonce, met à jour la Live Activity et l'écran.
    func handleTick() async {
        defer {
            handledTickCount += 1
            resumeWaiters()
        }
        guard var active = run, !active.isPaused else { return }
        let date = now()
        let lostSignal = active.dropSignalIfSilent(at: date)
        if lostSignal { logger.notice("Course : plus de point GPS, retour en recherche du signal") }
        var effects = RunEffects(generation: active.generation)
        let events = active.intervalEvents(at: date)
        if !events.isEmpty, preferences.announcesKilometres { effects.texts = events.map(spokenText) }
        if !events.isEmpty || date.timeIntervalSince(active.lastActivityUpdate) >= Self.activityInterval {
            active.lastActivityUpdate = date
            effects.updatesActivity = true
        }
        if date.timeIntervalSince(active.lastDraftWrite) >= Self.draftInterval {
            active.markDraftWritten(at: date)
            effects.savesDraft = true
        }
        guard effects.savesDraft || effects.updatesActivity || lostSignal else { return }
        run = active
        if !events.isEmpty { refreshKeepAlive() }
        await apply(effects, for: active.sessionID)
        if !events.isEmpty || lostSignal { publish() }
    }

    /// Les effets d'un changement, joués seulement si la course est toujours celle en cours : une fin pendant l'attente ne doit
    /// pas voir un brouillon réécrit après coup. Le brouillon passe en premier, pour la reprise après un crash ; c'est le plus
    /// récent qui est écrit, pas celui d'avant une attente pendant laquelle d'autres points sont arrivés.
    ///
    /// La Live Activity et le rappel dépendent de la pause : une pause ou une reprise terminée pendant l'attente a joué ses propres
    /// effets, et ceux calculés avant elle ne s'appliquent plus. La Live Activity est construite au moment de l'envoi.
    func apply(_ effects: RunEffects, for sessionID: UUID) async {
        if effects.savesDraft, let draft = run?.draft, draft.sessionID == sessionID { try? await drafts.save(draft) }
        if effects.updatesActivity, let active = unchanged(sessionID, effects.generation) {
            await activity.update(activityState(of: active, at: now()))
        }
        switch effects.reminder {
        case .schedule(let date)? where unchanged(sessionID, effects.generation) != nil:
            await reminders.scheduleForgotten(at: date)
        case .cancel? where unchanged(sessionID, effects.generation) != nil:
            await reminders.cancelForgotten()
        default: break
        }
        for text in effects.texts where isCurrent(sessionID) {
            await announcer.announce(text)
        }
    }

    func isCurrent(_ sessionID: UUID) -> Bool {
        run?.sessionID == sessionID
    }

    /// La course en cours si c'est toujours la même, sans pause ni reprise depuis `generation`.
    func unchanged(_ sessionID: UUID, _ generation: Int) -> ActiveRun? {
        guard let active = run, active.sessionID == sessionID, active.generation == generation else { return nil }
        return active
    }
}
