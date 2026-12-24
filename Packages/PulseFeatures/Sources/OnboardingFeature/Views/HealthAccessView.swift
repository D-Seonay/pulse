import PulseDesignSystem
import SwiftUI

/// Screen 2, `sante`: what Pulse reads in Apple Health, before the native dialog.
struct HealthAccessView: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingScreen(errorMessage: model.errorMessage) {
            OnboardingTitle(
                title: String(localized: "Pulse a besoin de lire tes nuits", bundle: .module),
                subtitle: String(
                    localized: "C'est ce qui permet de mesurer ta récupération au lieu de la deviner.", bundle: .module))
            ObsidianCard {
                VStack(alignment: .leading, spacing: 14) {
                    OnboardingInfoRow(
                        systemImage: "heart.fill",
                        title: String(localized: "Ton cœur pendant la nuit", bundle: .module),
                        detail: String(localized: "Variabilité et fréquence au repos", bundle: .module))
                    OnboardingInfoRow(
                        systemImage: "moon.zzz.fill",
                        title: String(localized: "Ton sommeil", bundle: .module),
                        detail: String(localized: "Durée et phases", bundle: .module))
                    OnboardingInfoRow(
                        systemImage: "clock.arrow.circlepath",
                        title: String(localized: "Tes entraînements passés", bundle: .module),
                        detail: String(localized: "Pour connaître ta charge dès aujourd'hui", bundle: .module))
                }
            }
            Text(String(
                localized: "Ces données restent sur ton iPhone. Tu peux retirer l'accès à tout moment dans les réglages.",
                bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
        } footer: {
            OnboardingButton(
                title: String(localized: "Autoriser dans Apple Santé", bundle: .module),
                identifier: OnboardingIdentifiers.healthAllow, style: PrimaryButtonStyle()
            ) { await model.allowHealth() }
            OnboardingButton(
                title: String(localized: "Continuer sans Apple Santé", bundle: .module),
                identifier: OnboardingIdentifiers.healthSkip, style: LinkButtonStyle()
            ) { await model.skipHealth() }
        }
    }
}

#if DEBUG
#Preview {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .health))
}

#Preview("Apple Health, accessibility XL") {
    OnboardingFlowView(model: OnboardingPreviewSupport.model(step: .health))
        .dynamicTypeSize(.accessibility3)
}
#endif
