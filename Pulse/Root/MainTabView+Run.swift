import RunFeature
import SwiftUI

/// The run in the tabs: its interrupted-run alert, its forgotten-run alert and its errors.
extension MainTabView {
    /// « Course interrompue : enregistrer 4,2 km jusqu'à 7 h 52 ? » (spec V2a §5.4).
    var recoveryTitle: String {
        run.recovery.map { RunText.recoveryMessage($0, calendar: dependencies.calendar) } ?? ""
    }

    @ViewBuilder
    var recoveryActions: some View {
        Button(String(localized: "Enregistrer")) { answerRecovery { await run.saveInterruptedRun() } }
            .keyboardShortcut(.defaultAction)
        Button(String(localized: "Supprimer"), role: .destructive) { answerRecovery { await run.discardInterruptedRun() } }
    }

    private func answerRecovery(_ action: @escaping @MainActor () async -> Void) {
        isAnsweringRecovery = true
        Task {
            await action()
            isAnsweringRecovery = false
        }
    }

    /// « Course toujours en cours ? Pulse peut la terminer à 7 h 52, ton dernier déplacement. »
    var forgottenTitle: String {
        run.forgottenEnd.map { RunText.forgottenMessage($0, calendar: dependencies.calendar) } ?? ""
    }

    @ViewBuilder
    var forgottenActions: some View {
        if let end = run.forgottenEnd {
            let time = RunText.clock(end, calendar: dependencies.calendar)
            Button(String(localized: "Terminer à \(time)")) { Task { await run.finishAtForgottenEnd() } }
                .keyboardShortcut(.defaultAction)
            Button(String(localized: "Continuer"), role: .cancel) { run.dismissForgotten() }
        }
    }

    // The resume alert waits for the coordinator's answer, and the forgotten one resolves in its button (« Terminer » reads
    // the proposed time after the dismissal): a dismissal without a button changes nothing. A failed save shows its error
    // first, then the resume alert comes back.
    var isShowingRecovery: Binding<Bool> {
        Binding(get: { run.recovery != nil && !run.isPresented && !isAnsweringRecovery && run.errorMessage == nil },
                set: { _ in })
    }

    var isShowingForgotten: Binding<Bool> {
        Binding(get: { run.forgottenEnd != nil }, set: { _ in })
    }

    /// The run error shows on the run screen when it is open, on the tabs otherwise.
    func isShowingRunError(presented: Bool) -> Binding<Bool> {
        Binding(get: { run.errorMessage != nil && run.isPresented == presented },
                set: { if !$0 { run.errorMessage = nil } })
    }
}
