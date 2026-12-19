import PulseDesignSystem
import SwiftUI

/// L'écran de la séance avec la suite de « Terminer » et d'« Abandonner » (spec M4 §14.6, §16, §17) : la confirmation s'il reste
/// des séries prévues, l'abandon proposé quand aucune série n'est validée, l'alerte de la séance oubliée avec l'heure proposée,
/// puis le récap en plein écran, qu'on ferme en enregistrant ou en revenant à la séance. `onFinished` est appelé une fois la
/// séance enregistrée ou abandonnée (`LiveSessionCoordinator.didFinish`).
public struct FinishFlow: View {
    private let model: LiveSessionModel
    @State private var flow: FinishFlowModel

    public init(model: LiveSessionModel, onFinished: @escaping @MainActor () -> Void) {
        self.init(model: model, flow: FinishFlowModel(live: model, onFinished: onFinished))
    }

    /// La suite tenue par `LiveSessionCoordinator.finishFlow()`, qui peut s'ouvrir sur l'alerte de la séance oubliée.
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

    /// Le chevron qui réduit l'écran ; aucun pour une saisie après coup, qui n'a pas de bandeau pour revenir.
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

    /// Ce que le oui fait perdre : rien n'est enregistré sans série validée ni pour une saisie annulée ; un abandon garde les
    /// séries validées.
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

    // MARK: Séance oubliée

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
                // Sans série validée, terminer revient à abandonner : le bouton le dit.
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

    // MARK: Liaisons

    // Un bouton résout l'état avant que la fenêtre se ferme ; une fermeture sans bouton annule.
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
    /// Le récap en plein écran sur iPhone ; la feuille du Mac, où les tests tournent, n'a pas de plein écran.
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
