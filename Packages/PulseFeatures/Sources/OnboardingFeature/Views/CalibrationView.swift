import CheckInFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Écran 6, `calibration` : la lecture des nuits, puis le premier score avec sa ligne de base, ou le check-in à sa place.
struct CalibrationView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        switch model.calibration {
        case .idle:
            ReadingView(progress: 0)
        case .reading(let progress):
            ReadingView(progress: progress)
        case .scored(let recovery, let baseline):
            ScoredView(model: model, recovery: recovery, baseline: baseline)
        case .needsCheckIn:
            checkIn
        }
    }

    /// Pas de score mesuré : trois questions à la place. Même squelette que les autres écrans : le contenu défile, le bouton
    /// reste en bas, inactif tant qu'une question attend sa réponse ; l'erreur d'enregistrement s'affiche juste au-dessus.
    private var checkIn: some View {
        OnboardingScreen(errorMessage: model.errorMessage) {
            OnboardingTitle(title: String(localized: "Trois questions pour ton premier score", bundle: .module),
                            subtitle: explanation)
            CheckInQuestions(form: model.checkIn)
            Text(CheckInText.increaseNote)
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
        } footer: {
            OnboardingButton(
                title: String(localized: "Utiliser ce score aujourd'hui", bundle: .module),
                identifier: OnboardingIdentifiers.checkInSubmit, style: PrimaryButtonStyle()
            ) { await model.submitCheckIn() }
                .disabled(model.checkIn.answers == nil)
        }
    }

    private var explanation: String {
        OnboardingCopy.calibrationExplanation(healthSkipped: model.healthSkipped)
    }
}

/// La lecture des 60 jours d'Apple Santé : une barre de progression et une phrase.
private struct ReadingView: View {
    let progress: Double

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView(value: min(max(progress, 0), 1))
                .tint(PulsePalette.text)
                .frame(maxWidth: 240)
            Text(String(localized: "Lecture de tes nuits…", bundle: .module))
                .font(.headline)
                .foregroundStyle(PulsePalette.text)
            Text(String(localized: "Pulse calcule ta récupération de ce matin.", bundle: .module))
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
            Spacer()
            Spacer()
        }
        .padding(PulseMetrics.spacing)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Bonne nuit") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .goodNight))
}

#Preview("Trois nuits") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .threeNights))
}

#Preview("Bonne nuit, accessibilité XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .goodNight))
        .dynamicTypeSize(.accessibility3)
}

#Preview("Trois nuits, accessibilité XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .threeNights))
        .dynamicTypeSize(.accessibility3)
}
#endif
