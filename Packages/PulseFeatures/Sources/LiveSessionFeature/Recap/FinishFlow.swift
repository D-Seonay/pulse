import PulseDesignSystem
import SwiftUI

/// The session screen with the sequel to « Terminer » and « Abandonner » (spec M4 §14.6, §16, §17): the confirmation if
/// planned sets remain, the abandon offered when no set is validated, the forgotten session alert with the suggested time,
/// then the full-screen recap, closed by saving or by going back to the session. `onFinished` is called once the session
/// is saved or abandoned (`LiveSessionCoordinator.didFinish`).
public struct FinishFlow: View {
    private let model: LiveSessionModel
    @State private var flow: FinishFlowModel

    public init(model: LiveSessionModel, onFinished: @escaping @MainActor () -> Void) {
        self.init(model: model, flow: FinishFlowModel(live: model, onFinished: onFinished))
    }

    /// The sequel held by `LiveSessionCoordinator.finishFlow()`, which can open on the forgotten session alert.
    public init(model: LiveSessionModel, flow: FinishFlowModel) {
        self.model = model
        _flow = State(initialValue: flow)
    }

    public var body: some View {
        LiveSessionView(model: model, showsPhotoButton: flow.recap == nil, onFinish: { Task { await flow.finishTapped() } },
                        onAbandon: { flow.abandonTapped() }, onMinimize: minimizeAction)
            .confirmationDialog(confirmationTitle, isPresented: isShowingConfirmation, titleVisibility: .visible) {
                confirmationActions
            } message: {
                if let message = confirmationMessage { Text(message) }
            }
            .alert(forgottenTitle, isPresented: isShowingForgotten) {
                forgottenActions
            }
            .alert(String(localized: "Abandon impossible", bundle: .module), isPresented: isShowingError) {
                Button(String(localized: "OK", bundle: .module)) { flow.dismissError() }
            } message: {
                Text(flow.errorMessage ?? "")
            }
            .recapCover(item: recapBinding) { recap in
                RecapView(model: recap, calendar: flow.calendar, onSaved: { flow.recapSaved() },
                          onResume: { flow.resumeFromRecap() })
                    .interactiveDismissDisabled()
            }
    }

    /// The chevron that minimizes the screen; none for an after-the-fact entry, which has no banner to come back.
    private var minimizeAction: (() -> Void)? {
        guard flow.canMinimize else { return nil }
        return { flow.minimize() }
    }

    // MARK: Confirmation

    private var confirmationTitle: String {
        switch flow.confirmation {
        case .unfinished(let remaining): FinishFlowModel.remainingText(remaining)
        case .nothingValidated: FinishFlowModel.nothingValidatedTitle
        case .abandon, nil:
            if model.session.isPastEntry {
                String(localized: "Annuler la saisie ?", bundle: .module)
            } else {
                String(localized: "Abandonner la séance ?", bundle: .module)
            }
        }
    }

    /// What the yes makes you lose: nothing is saved without a validated set or for a canceled entry; an abandon keeps the
    /// validated sets.
    private var confirmationMessage: String? {
        switch flow.confirmation {
        case .nothingValidated: FinishFlowModel.nothingValidatedMessage
        case .abandon:
            if model.session.isPastEntry {
                String(localized: "Rien n'est enregistré.", bundle: .module)
            } else {
                String(localized: "Les séries validées sont gardées, les autres ne sont pas enregistrées.", bundle: .module)
            }
        case .unfinished, nil: nil
        }
    }

    @ViewBuilder
    private var confirmationActions: some View {
        if flow.confirmation == .abandon || flow.confirmation == .nothingValidated {
            Button(model.session.isPastEntry ? String(localized: "Annuler la saisie", bundle: .module)
                    : String(localized: "Abandonner", bundle: .module), role: .destructive) { flow.confirm() }
        } else {
            Button(String(localized: "Terminer quand même", bundle: .module)) { flow.confirm() }
        }
        Button(model.session.isPastEntry ? String(localized: "Continuer la saisie", bundle: .module)
                : String(localized: "Continuer la séance", bundle: .module), role: .cancel) { flow.cancelConfirmation() }
    }

    // MARK: Forgotten session

    private var forgottenTitle: String {
        guard let prompt = flow.forgotten else { return "" }
        let time = FinishFlowModel.timeText(prompt.suggestedEnd, calendar: flow.calendar)
        return String(localized: "Séance commencée il y a longtemps : la terminer à \(time) ?", bundle: .module)
    }

    @ViewBuilder
    private var forgottenActions: some View {
        if let prompt = flow.forgotten {
            let time = FinishFlowModel.timeText(prompt.suggestedEnd, calendar: flow.calendar)
            if flow.closingForgottenAbandons {
                // Without a validated set, finishing amounts to abandoning: the button says so.
                Button(String(localized: "Abandonner", bundle: .module), role: .destructive) { flow.chooseEnd(usingSuggestion: true) }
            } else {
                Button(String(localized: "Terminer à \(time)", bundle: .module)) { flow.chooseEnd(usingSuggestion: true) }
                .keyboardShortcut(.defaultAction)
            }
            if prompt.isOnResume {
                Button(String(localized: "Continuer la séance", bundle: .module), role: .cancel) { flow.cancelForgotten() }
            } else {
                Button(String(localized: "Garder l'heure actuelle", bundle: .module)) { flow.chooseEnd(usingSuggestion: false) }
            }
        }
    }

    // MARK: Bindings

    // A button resolves the state before the window closes; a close without a button cancels.
    private var isShowingConfirmation: Binding<Bool> {
        Binding(get: { flow.confirmation != nil }, set: { if !$0 { flow.cancelConfirmation() } })
    }

    private var isShowingForgotten: Binding<Bool> {
        Binding(get: { flow.forgotten != nil }, set: { if !$0 { flow.cancelForgotten() } })
    }

    private var isShowingError: Binding<Bool> {
        Binding(get: { flow.errorMessage != nil }, set: { if !$0 { flow.dismissError() } })
    }

    private var recapBinding: Binding<RecapModel?> {
        Binding(get: { flow.recap }, set: { _ in })
    }
}

private extension View {
    /// The recap full screen on iPhone; the Mac sheet, where the tests run, has no full screen.
    func recapCover<Item: Identifiable & AnyObject, Content: View>(
        item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, content: content)
        #else
        sheet(item: item, content: content)
        #endif
    }
}

extension RecapModel: Identifiable {}
