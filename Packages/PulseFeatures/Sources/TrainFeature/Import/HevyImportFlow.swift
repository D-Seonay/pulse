import PulseDesignSystem
import SwiftUI

/// Le parcours d'import Hevy (spec M4 §13.3) : explication, résumé, correspondance, import avec progression puis bilan.
/// À présenter dans la pile de l'onglet « Séance » ; `onShowHistory` ouvre l'historique, `onFinish` quitte le parcours.
public struct HevyImportFlow: View {
    @State private var model: HevyImportModel
    private let onShowHistory: (() -> Void)?
    private let onFinish: () -> Void

    /// Le modèle est gardé par l'écran : le premier reçu l'emporte, comme le veut `@State`. Sans `onShowHistory` (Mes données,
    /// onboarding), le bilan n'offre que « Terminer ».
    public init(model: HevyImportModel, onShowHistory: (() -> Void)? = nil, onFinish: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.onShowHistory = onShowHistory
        self.onFinish = onFinish
    }

    public var body: some View {
        content
            .background(PulsePalette.background)
            .navigationTitle(String(localized: "Importer depuis Hevy", bundle: .module))
            .pulseInlineTitle()
            .navigationBarBackButtonHidden(hidesBackButton)
            .pulseAnnounce(model.doneAnnouncement)
            .pulseAnnounceError(model.failureAnnouncement)
    }

    @ViewBuilder
    private var content: some View {
        switch model.step {
        case .intro:
            HevyIntroView(model: model)
        case .reading:
            HevyProgressView(title: String(localized: "Lecture du fichier…", bundle: .module), progress: nil)
        case .summary:
            HevySummaryView(model: model)
        case .mapping:
            HevyMappingView(model: model)
        case .importing(let progress):
            HevyProgressView(title: String(localized: "Import en cours…", bundle: .module), progress: progress)
        case .done(let result):
            HevyResultView(result: result, onShowHistory: onShowHistory, onFinish: onFinish)
        case .failed(let message):
            HevyFailureView(message: message, canReturnToMapping: model.preview != nil, model: model)
        }
    }

    /// Pas de retour pendant l'import, ni pendant la correspondance : le modèle est recréé à chaque ouverture, et la flèche
    /// perdrait tous les choix faits (issue #330). La correspondance a son propre « Retour au résumé ».
    private var hidesBackButton: Bool {
        switch model.step {
        case .importing, .mapping: true
        default: false
        }
    }
}

/// Une attente : le fichier est lu, ou l'import tourne (avec sa part faite).
private struct HevyProgressView: View {
    let title: String
    let progress: Double?

    var body: some View {
        VStack(spacing: PulseSpacing.lg) {
            if let progress {
                ProgressView(value: progress)
                    .accessibilityLabel(title)
                    .accessibilityValue(progress.formatted(.percent.precision(.fractionLength(0))))
                Text(progress.formatted(.percent.precision(.fractionLength(0))))
                    .font(PulseFont.value(.title2))
                    .foregroundStyle(PulsePalette.text)
                    .accessibilityHidden(true)
            } else {
                ProgressView()
                    .accessibilityLabel(title)
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(PulsePalette.text)
            if progress != nil {
                Text(String(localized: "Garde l'écran ouvert jusqu'à la fin.", bundle: .module))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
        }
        .multilineTextAlignment(.center)
        .padding(PulseMetrics.spacing)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Ce qui a échoué, et comment repartir : revenir à la correspondance (échec de l'import) ou choisir un autre fichier.
private struct HevyFailureView: View {
    let message: String
    let canReturnToMapping: Bool
    let model: HevyImportModel

    var body: some View {
        VStack(spacing: PulseSpacing.lg) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundStyle(PulsePalette.signal)
                .accessibilityHidden(true)
            Text(message)
                .font(.headline)
                .foregroundStyle(PulsePalette.text)
                .multilineTextAlignment(.center)
            if canReturnToMapping {
                Button(String(localized: "Revenir aux correspondances", bundle: .module)) { model.showMapping() }
                    .buttonStyle(PrimaryButtonStyle())
                restartButton
                    .buttonStyle(SecondaryButtonStyle())
            } else {
                restartButton
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(PulseMetrics.spacing)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    private var restartButton: some View {
        Button(String(localized: "Choisir un autre fichier", bundle: .module)) { model.restart() }
            .accessibilityIdentifier(TrainIdentifiers.hevyImportRestart)
    }
}
