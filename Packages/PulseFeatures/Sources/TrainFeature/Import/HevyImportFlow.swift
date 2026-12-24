import PulseDesignSystem
import SwiftUI

/// The Hevy import flow (spec M4 §13.3): explanation, summary, mapping, import with progress, then recap.
/// To present in the stack of the « Séance » tab; `onShowHistory` opens the history, `onFinish` leaves the flow.
public struct HevyImportFlow: View {
    @State private var model: HevyImportModel
    private let onShowHistory: (() -> Void)?
    private let onFinish: () -> Void

    /// The screen keeps the model: the first one received wins, as `@State` works. Without `onShowHistory` (the My Data screen,
    /// onboarding), the recap offers only « Terminer ».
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

    /// No back button during the import, nor during the mapping: the model is recreated at each opening, and the arrow would
    /// lose all the choices made (issue #330). The mapping has its own « Retour au résumé ».
    private var hidesBackButton: Bool {
        switch model.step {
        case .importing, .mapping: true
        default: false
        }
    }
}

/// A wait: the file is being read, or the import is running (with its share done).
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

/// What failed, and how to start again: go back to the mapping (import failure) or choose another file.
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
