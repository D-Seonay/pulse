import CheckInFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Screen 7, `calibration`: the reading of the nights, then the first score with its baseline, or the check-in in its place.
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

    /// No measured score: three questions instead. Same skeleton as the other screens: the content scrolls, the button stays
    /// at the bottom, inactive while a question awaits its answer; the save error shows just above it.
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

/// The reading of the 60 days of Apple Health: a progress bar and a sentence.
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
#Preview("Good night") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .goodNight))
}

#Preview("Three nights") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .threeNights))
}

#Preview("Good night, accessibility XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .goodNight))
        .dynamicTypeSize(.accessibility3)
}

#Preview("Three nights, accessibility XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .calibration, scenario: .threeNights))
        .dynamicTypeSize(.accessibility3)
}
#endif
