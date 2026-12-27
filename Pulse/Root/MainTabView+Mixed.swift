import MixedSessionFeature
import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The mixed day (Hyrox style) in the tabs: its full screen, its resume banner, its interrupted-session alert and the « one
/// session at a time » rule between the strength session, the run and the mixed day.
extension MainTabView {
    /// The mixed day's full screen, on a view of its own: two full screens on the same view get in each other's way. The
    /// interrupted-session alert and the errors show on the tabs; an error raised while the screen is open shows on it.
    func mixedFlowLayer(_ content: some View) -> some View {
        ZStack {
            content
        }
        .fullScreenCover(isPresented: $mixed.isPresented, onDismiss: refreshTabs) {
            MixedFlowView(coordinator: mixed)
                .alert(mixed.errorMessage ?? "", isPresented: isShowingMixedError(presented: true)) {
                    Button(String(localized: "OK")) { mixed.errorMessage = nil }
                }
        }
        .alert(mixedRecoveryTitle, isPresented: isShowingMixedRecovery) {
            mixedRecoveryActions
        }
        .alert(mixed.errorMessage ?? "", isPresented: isShowingMixedError(presented: false)) {
            Button(String(localized: "OK")) { mixed.errorMessage = nil }
        }
    }

    /// « Reprendre » for a mixed day going without being on screen: the step, the total time, and the running screen again.
    @ViewBuilder
    var resumeMixedBar: some View {
        if let snapshot = mixed.current, !mixed.isPresented {
            ResumeMixedBar(snapshot: snapshot, content: dependencies.content, onResume: mixed.resume)
                .padding(.horizontal, PulseMetrics.spacing)
                .padding(.bottom, 8)
        }
    }

    // MARK: One session at a time

    /// A mixed day in progress prevents a strength session or a run from starting: « Une séance Hyrox est en cours. » True
    /// when it did, after showing the message.
    func refusesStartDuringMixedDay() -> Bool {
        guard mixed.current != nil else { return false }
        mixed.errorMessage = String(localized: "Une séance Hyrox est en cours.")
        return true
    }

    // MARK: Interrupted session

    /// « Séance Hyrox interrompue : enregistrer les étapes faites (5/16) ? »; without a completed step, nothing to save.
    private var mixedRecoveryTitle: String {
        guard let draft = mixed.recovery else { return "" }
        let done = draft.stepEnds.count
        guard done > 0 else { return String(localized: "Séance Hyrox interrompue, sans étape terminée.") }
        let total = draft.circuit.sequence.count
        return String(localized: "Séance Hyrox interrompue : enregistrer les étapes faites (\(done)/\(total)) ?")
    }

    @ViewBuilder
    private var mixedRecoveryActions: some View {
        if mixed.recovery?.stepEnds.isEmpty == false {
            Button(String(localized: "Enregistrer")) { answerMixedRecovery { await mixed.saveInterrupted() } }
                .keyboardShortcut(.defaultAction)
        }
        Button(String(localized: "Supprimer"), role: .destructive) { answerMixedRecovery { await mixed.discardInterrupted() } }
    }

    private func answerMixedRecovery(_ action: @escaping @MainActor () async -> Void) {
        isAnsweringMixedRecovery = true
        Task {
            await action()
            isAnsweringMixedRecovery = false
        }
    }

    /// Like the run's: it waits for the coordinator's answer, and a failed save shows its error first. Never over a full
    /// screen (the mixed day's, the run's, the live session's), nor over a recap still owed and reopened: it comes once the
    /// flow is closed.
    private var isShowingMixedRecovery: Binding<Bool> {
        Binding(get: {
            mixed.recovery != nil && !mixed.isPresented && !run.isPresented && !liveSession.isPresented
                && mixed.model?.recap == nil && !isAnsweringMixedRecovery && mixed.errorMessage == nil
        }, set: { _ in })
    }

    /// The mixed day's error shows on its screen when it is open, on the tabs otherwise.
    private func isShowingMixedError(presented: Bool) -> Binding<Bool> {
        Binding(get: { mixed.errorMessage != nil && mixed.isPresented == presented },
                set: { if !$0 { mixed.errorMessage = nil } })
    }
}
