import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The running screen: what it shows from the session followed by the coordinator, and its gestures.
extension MixedModel {
    /// The session in progress, as the coordinator follows it.
    public var snapshot: MixedSnapshot? {
        coordinator?.current
    }

    /// The step under way; `nil` before the first state or once every step is done.
    var currentPosition: MixedStepPosition? {
        guard let snapshot, let index = snapshot.progress.currentIndex else { return nil }
        let sequence = snapshot.draft.circuit.sequence
        return sequence.indices.contains(index) ? sequence[index] : nil
    }

    /// The step after the current one; `nil` on the last step.
    var nextPosition: MixedStepPosition? {
        guard let snapshot, let index = snapshot.progress.currentIndex else { return nil }
        let sequence = snapshot.draft.circuit.sequence
        return sequence.indices.contains(index + 1) ? sequence[index + 1] : nil
    }

    var isLastStep: Bool {
        currentPosition != nil && nextPosition == nil
    }

    /// Every step is done: the clock stopped at the last tap and the session is saved once « Annuler » expires.
    var isFinishing: Bool {
        snapshot.map { $0.progress.currentIndex == nil } ?? false
    }

    /// « Étape suivante », « Terminer » on the last step and while the session waits to be saved.
    var advanceTitle: String {
        MixedScreenText.advanceTitle(isLast: isLastStep || isFinishing)
    }

    /// « Annuler » stays a few seconds after each step change.
    var showsUndo: Bool {
        snapshot?.canUndo ?? false
    }

    var isPaused: Bool {
        guard let last = snapshot?.draft.pauses.last else { return false }
        return last.end == nil
    }

    /// « Tour 3/8 »; « Étape 3/8 » for a single-round circuit, where the round says nothing.
    var progressText: String? {
        guard let snapshot, let position = currentPosition, let index = snapshot.progress.currentIndex else { return nil }
        let circuit = snapshot.draft.circuit
        return circuit.rounds > 1 ? MixedScreenText.roundProgress(round: position.round, of: circuit.rounds)
            : MixedScreenText.stepProgress(step: index + 1, of: circuit.sequence.count)
    }

    /// « Ensuite : SkiErg · 1000 m », « Dernière étape ».
    var nextText: String? {
        guard currentPosition != nil else { return nil }
        guard let next = nextPosition else { return MixedScreenText.lastStep }
        return MixedScreenText.next(name: stepName(next.step), detail: MixedText.detail(next.step))
    }

    // MARK: Gestures

    /// « Étape suivante »: a double vibration when the step changed (a tap within 2 s of the previous one is ignored, and
    /// vibrates nothing). The last step stops the clock; the session is saved once « Annuler » expires, or at once on
    /// « Terminer » 2 s or more later, and its recap opens.
    /// The button stays disabled until the step change, and a finish with its recap, are done.
    public func advance() async {
        guard phase == .running, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        let service = environment.service
        guard let before = await service.current()?.draft.stepEnds.count else {
            // Already over (from the Live Activity): its recap opens.
            await coordinator?.sessionEnded()
            return
        }
        await service.advance()
        let after = await service.current()
        if after.map({ $0.draft.stepEnds.count > before }) ?? true { PulseHaptics.validation() }
        coordinator?.update(after)
        if after == nil { await coordinator?.sessionEnded() }
    }

    /// « Annuler »: the last step comes back as current.
    public func undo() async {
        guard phase == .running, showsUndo else { return }
        await environment.service.undo()
        PulseHaptics.soft()
        coordinator?.update(await environment.service.current())
    }

    public func pause() async {
        guard phase == .running else { return }
        await environment.service.pause()
        coordinator?.update(await environment.service.current())
    }

    public func resume() async {
        guard phase == .running else { return }
        await environment.service.resume()
        coordinator?.update(await environment.service.current())
    }

    /// « Arrêter », once confirmed: « Enregistrer » keeps the completed steps and opens the recap, « Supprimer » saves
    /// nothing and closes the flow.
    public func stop(saving: Bool) async {
        guard phase == .running, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        await environment.service.stop(saving: saving)
        await coordinator?.sessionEnded()
    }

    /// Minimizes the running screen: the session goes on, the resume bar reopens it. Once every step is done, leaving the
    /// screen saves the session at once, ending at the last tap, and its recap opens.
    public func minimize() async {
        guard isFinishing else {
            coordinator?.isPresented = false
            return
        }
        guard phase == .running, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        await environment.service.finishPending()
        await coordinator?.sessionEnded()
    }
}
