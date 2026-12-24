import Foundation
import Observation
import PulseDomain
import PulseServices

/// Prepares, presents and resumes the single run (spec V2a §4.2, §4.3, §5.4); feeds the « Reprendre la course » banner and
/// the app's resume and forgotten-run alerts. A single `RunModel` exists per run, from start to recap.
@MainActor
@Observable
public final class RunCoordinator {
    /// The run in progress in this process, followed by the service's state stream; `nil` at start and at recap.
    public private(set) var current: RunSnapshot?
    public var isPresented = false
    /// An interrupted run to save or delete: the app shows it in an alert.
    public private(set) var recovery: RunRecoveryOffer?
    /// The last movement of a run probably forgotten: the app offers to end the run there.
    public private(set) var forgottenEnd: Date?
    public var errorMessage: String?

    @ObservationIgnored let environment: RunEnvironment
    @ObservationIgnored private var runModel: RunModel?
    @ObservationIgnored private var subscription: Task<Void, Never>?
    @ObservationIgnored private var isRefreshing = false

    public init(environment: RunEnvironment) {
        self.environment = environment
    }

    /// Opens the start screen. A run already in progress is presented instead; a strength session in progress or a pending
    /// interrupted run prevents it.
    public func prepare(_ launch: RunLaunch) {
        if current != nil {
            isPresented = true
            return
        }
        guard !environment.isStrengthSessionActive() else {
            errorMessage = RunText.strengthSessionActive
            return
        }
        guard recovery == nil else {
            errorMessage = String(localized: "Une course interrompue attend : enregistre-la ou supprime-la d'abord.",
                                  bundle: .module)
            return
        }
        errorMessage = nil
        runModel = RunModel(phase: .start(launch), coordinator: self)
        isPresented = true
    }

    /// At launch and on return to the foreground. A run of this process resumes its state and, when open, offers to be ended if
    /// it seems forgotten. Otherwise, the draft of a previous run is attached if its HealthKit workout is still running (the run
    /// screen reopens), or offered for saving.
    public func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let service = environment.service
        if let snapshot = await service.current() {
            showRunning(snapshot)
            if isPresented { forgottenEnd = await service.forgottenEnd() }
            return
        }
        // The followed run ended outside the screen: it closes instead of waiting for a state that will never come.
        if current != nil { close() }
        guard let offer = await service.recoveryOffer() else {
            recovery = nil
            return
        }
        if offer.isStillRecording, let snapshot = await service.reattach() {
            recovery = nil
            showRunning(snapshot)
            isPresented = true
            // A run forgotten and then attached at relaunch (reminder tapped) also offers to be ended.
            forgottenEnd = await service.forgottenEnd()
        } else {
            recovery = offer
        }
    }

    /// « Reprendre » on the banner: reopens the run screen, with the forgotten alert if the run seems forgotten.
    public func resume() async {
        guard current != nil else { return }
        isPresented = true
        forgottenEnd = await environment.service.forgottenEnd()
    }

    /// The run's model, created once per run. With no prepared run, that of a free run.
    public func model() -> RunModel {
        if let runModel { return runModel }
        let model = RunModel(phase: current == nil ? .start(.free()) : .running, coordinator: self)
        runModel = model
        return model
    }

    // MARK: Resume and forgotten

    /// « Enregistrer » on the interrupted run alert: the run is saved up to its last movement, then its recap opens for the RPE
    /// and the note. A failure keeps the offer: the alert comes back after the error message.
    public func saveInterruptedRun() async {
        do {
            let data = try await environment.service.saveInterrupted()
            recovery = nil
            showRecap(data)
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu enregistrer la course interrompue.", bundle: .module)
        }
    }

    /// « Supprimer » on the interrupted run alert: nothing is saved.
    public func discardInterruptedRun() async {
        await environment.service.discard()
        recovery = nil
    }

    /// « Terminer » on the forgotten alert: the run stops at its last movement and the recap opens.
    public func finishAtForgottenEnd() async {
        guard let end = forgottenEnd else { return }
        forgottenEnd = nil
        do {
            showRecap(try await environment.service.finish(at: end))
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu terminer la course.", bundle: .module)
        }
    }

    /// « Continuer » on the forgotten alert.
    public func dismissForgotten() {
        forgottenEnd = nil
    }

    // MARK: Run lifecycle

    /// The run is going: its state is followed and the model moves to the run screen.
    func showRunning(_ snapshot: RunSnapshot) {
        current = snapshot
        model().showRunning()
        if subscription == nil { subscribe() }
    }

    /// A state read directly from the service, without waiting for the stream (pause and resume from the screen).
    func update(_ snapshot: RunSnapshot?) {
        current = snapshot
    }

    /// The run is finished: its recap opens.
    func showRecap(_ data: RunRecapData) {
        endRunning()
        forgottenEnd = nil
        model().showRecap(data)
        isPresented = true
    }

    /// Recap saved or deleted, or start canceled: no more screen or model.
    func close() {
        endRunning()
        runModel = nil
        isPresented = false
    }

    private func endRunning() {
        subscription?.cancel()
        subscription = nil
        current = nil
    }

    /// Follows the service's state stream: a single subscriber, ended with the run. A value that arrives after tracking stopped
    /// is ignored.
    private func subscribe() {
        let service = environment.service
        subscription = Task { [weak self] in
            let snapshots = await service.snapshots()
            for await snapshot in snapshots {
                guard !Task.isCancelled, let self else { return }
                self.current = snapshot
            }
        }
    }
}
