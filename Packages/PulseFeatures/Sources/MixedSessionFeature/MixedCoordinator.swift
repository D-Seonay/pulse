import Foundation
import Observation
import PulseDomain
import PulseServices

/// Prepares, presents and resumes the mixed day (Hyrox style); feeds the app's resume bar and its interrupted-session alert.
/// A single `MixedModel` exists per session, from the start screen to the recap. The session followed is remembered from the
/// service's states: when it ends (last « Étape suivante », here or from the Live Activity, or « Arrêter »), its recap opens
/// if it was saved, otherwise the flow closes.
@MainActor
@Observable
public final class MixedCoordinator {
    /// The session in progress in this process, followed by the service's state stream; `nil` at start and at recap.
    public private(set) var current: MixedSnapshot?
    public var isPresented = false
    /// The draft of an interrupted session to save or delete: the app shows it in an alert.
    public private(set) var recovery: MixedDraft?
    public var errorMessage: String?
    /// The screen's model, from « Démarrer » to « Terminer »; `nil` when no flow is open.
    public private(set) var model: MixedModel?

    @ObservationIgnored let environment: MixedEnvironment
    @ObservationIgnored private var subscription: Task<Void, Never>?
    /// The draft of the session followed, until its end is handled.
    @ObservationIgnored private var followed: MixedDraft?
    @ObservationIgnored private var isRefreshing = false
    /// The handling of the end of the session followed, while it reads the recap.
    @ObservationIgnored private var ending: Task<Void, Never>?

    public init(environment: MixedEnvironment) {
        self.environment = environment
    }

    /// Opens the start screen of a mixed day. A session already in progress is presented instead; a strength session, a run
    /// or an interrupted mixed session waiting for a decision prevents it.
    public func prepare(_ launch: SessionLaunch) {
        if current != nil {
            isPresented = true
            return
        }
        guard let circuit = launch.day?.mixedCircuit else { return }
        if environment.isStrengthSessionActive() {
            errorMessage = MixedScreenText.strengthSessionActive
            return
        }
        if environment.isRunActive() {
            errorMessage = MixedScreenText.runActive
            return
        }
        guard recovery == nil else {
            errorMessage = MixedScreenText.interruptedWaiting
            return
        }
        errorMessage = nil
        model = MixedModel(launch: launch, circuit: circuit, coordinator: self)
        isPresented = true
    }

    /// « Reprendre » on the resume bar: reopens the running screen.
    public func resume() {
        guard current != nil else { return }
        isPresented = true
    }

    /// At launch and on return to the foreground. A session of this process resumes its state; one that ended while the
    /// screen was away opens its recap. With no flow open, a recap still owed (the process died after a finish from the Live
    /// Activity) opens. Otherwise, the draft of a previous session is attached if its HealthKit workout still runs (the running
    /// screen reopens), or offered for saving.
    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let service = environment.service
        if let snapshot = await service.current() {
            showRunning(snapshot)
            return
        }
        if followed != nil {
            await sessionEnded()
            return
        }
        if model == nil, let pending = await service.pendingRecap() {
            showRecap(pending.recap, sessionID: pending.sessionID, title: pending.title, startedAt: pending.startedAt,
                      circuit: nil)
            // A draft waiting as well is offered once the recap is done; no reattachment over the open recap.
            recovery = await service.recoveryOffer()
            return
        }
        guard let draft = await service.recoveryOffer() else {
            recovery = nil
            return
        }
        if await service.reattach(), let snapshot = await service.current() {
            recovery = nil
            showRunning(snapshot)
            isPresented = true
        } else {
            recovery = draft
        }
    }

    // MARK: Interrupted session

    /// « Enregistrer » on the interrupted session alert: the completed steps are saved, then the recap opens.
    public func saveInterrupted() async {
        guard let draft = recovery else { return }
        let service = environment.service
        await service.saveInterrupted()
        recovery = nil
        guard let recap = await service.recap(sessionID: draft.sessionID, circuit: draft.circuit) else {
            // Nothing saved: no completed step, or a failed save whose draft is offered again.
            recovery = await service.recoveryOffer()
            if recovery != nil { errorMessage = MixedScreenText.interruptedNotSaved }
            return
        }
        showRecap(recap, of: draft)
    }

    /// « Supprimer » on the interrupted session alert: nothing is saved.
    public func discardInterrupted() async {
        await environment.service.discardInterrupted()
        recovery = nil
    }

    // MARK: Session lifecycle

    /// The session is going: its state is followed and the model moves to the running screen.
    func showRunning(_ snapshot: MixedSnapshot) {
        current = snapshot
        followed = snapshot.draft
        if let model {
            model.showRunning()
        } else {
            model = MixedModel(circuit: snapshot.draft.circuit, coordinator: self)
        }
        if subscription == nil { subscribe() }
    }

    /// A state read directly from the service, without waiting for the stream (a gesture from the screen).
    func update(_ snapshot: MixedSnapshot?) {
        current = snapshot
        if let snapshot { followed = snapshot.draft }
    }

    /// The session followed may be over: called by the screen after its last step or « Arrêter », by the end of the state
    /// stream and by `refresh()`. Only the first call acts; the others wait for it.
    func sessionEnded() async {
        if let ending {
            await ending.value
            return
        }
        guard followed != nil else { return }
        // Its own task: the subscription that calls this is cancelled by `endRunning`, and a second caller waits for it.
        let task = Task { await handleEnd() }
        ending = task
        await task.value
        ending = nil
    }

    /// The service first finishes saving: after the last step or « Arrêter », `current()` is `nil` while the session is still
    /// being saved, and its recap is not readable yet. A session still going (a tap the 2 s guard ignored) is followed again.
    /// Otherwise its recap opens if it was saved; if not, the flow closes and a draft left by a failed save is offered.
    private func handleEnd() async {
        let service = environment.service
        await service.settled()
        if let snapshot = await service.current() {
            showRunning(snapshot)
            return
        }
        guard let draft = followed else { return }
        followed = nil
        endRunning()
        if let recap = await service.recap(sessionID: draft.sessionID, circuit: draft.circuit) {
            showRecap(recap, of: draft)
        } else {
            close()
            recovery = await service.recoveryOffer()
        }
    }

    /// Recap done or start canceled: no more screen or model.
    func close() {
        endRunning()
        followed = nil
        model = nil
        isPresented = false
    }

    private func showRecap(_ recap: MixedRecap, of draft: MixedDraft) {
        showRecap(recap, sessionID: draft.sessionID, title: draft.title, startedAt: draft.startedAt, circuit: draft.circuit)
    }

    /// `circuit`: the circuit done, which tells a stopped session; `nil` for a recap rebuilt from the saved session alone.
    private func showRecap(_ recap: MixedRecap, sessionID: UUID, title: String, startedAt: Date, circuit: MixedCircuit?) {
        let model = model ?? MixedModel(circuit: circuit ?? MixedCircuit(rounds: 1, steps: []), coordinator: self)
        self.model = model
        model.showRecap(MixedRecapModel(recap: recap, sessionID: sessionID, title: title, startedAt: startedAt,
                                        plannedSteps: circuit?.sequence.count, environment: environment) { [weak self] in
            self?.close()
        })
        isPresented = true
    }

    private func endRunning() {
        subscription?.cancel()
        subscription = nil
        current = nil
    }

    /// Follows the service's state stream, a single subscriber ended with the session. A stream that ends on its own means
    /// the session ended, possibly from the Live Activity.
    private func subscribe() {
        let service = environment.service
        subscription = Task { [weak self] in
            let snapshots = await service.snapshots()
            for await snapshot in snapshots {
                guard !Task.isCancelled, let self else { return }
                self.update(snapshot)
            }
            guard !Task.isCancelled, let self else { return }
            // Ended on its own: a session still going after all is subscribed to again.
            self.subscription = nil
            await self.sessionEnded()
        }
    }
}
