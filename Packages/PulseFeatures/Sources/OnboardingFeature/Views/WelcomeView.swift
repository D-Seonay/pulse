import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Écran 1, `bienvenue` : le logo, la promesse, un exemple de ce que le score change à la séance et « Commencer ».
struct WelcomeView: View {
    let model: OnboardingModel
    @Environment(\.pulseTheme) private var theme
    /// Le carré du logo grandit avec son pictogramme, en `.title` comme lui.
    @ScaledMetric(relativeTo: .title) private var logoSize: CGFloat = 56

    var body: some View {
        OnboardingScreen(errorMessage: model.errorMessage) {
            brand
            WelcomeExampleCard()
            Text(String(
                localized: """
                    Pulse lit ta récupération chaque matin et ajuste musculation et course pour que les deux \
                    progressent sans se nuire.
                    """,
                bundle: .module))
                .font(.body)
                .foregroundStyle(PulsePalette.text2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        } footer: {
            OnboardingButton(
                title: String(localized: "Commencer", bundle: .module), identifier: OnboardingIdentifiers.welcomeStart,
                style: PrimaryButtonStyle()
            ) { await model.begin() }
            Text(String(localized: "Pulse n'est pas un dispositif médical.", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
                .multilineTextAlignment(.center)
        }
    }

    private var brand: some View {
        let palette = PulsePalette.accent(for: theme)
        return VStack(spacing: PulseSpacing.md) {
            Image(systemName: "waveform.path.ecg")
                .font(.title.weight(.bold))
                .foregroundStyle(Color(palette.accentInk))
                .frame(width: logoSize, height: logoSize)
                .background(palette.gradient(startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous))
                .shadow(color: Color(palette.accent2).opacity(0.55), radius: 22, y: 8)
                .accessibilityHidden(true)
            Text(String(localized: "Ton corps décide de la séance du jour.", bundle: .module))
                .font(PulseFont.title(.title))
                .foregroundStyle(PulsePalette.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 28)
    }
}

#if DEBUG
#Preview {
    ZStack {
        PulsePalette.background.ignoresSafeArea()
        AuraBackground().ignoresSafeArea()
        WelcomeView(model: OnboardingPreviewSupport.model(step: .welcome))
    }
}

#Preview("Bienvenue, accessibilité XL") {
    ZStack {
        PulsePalette.background.ignoresSafeArea()
        AuraBackground().ignoresSafeArea()
        WelcomeView(model: OnboardingPreviewSupport.model(step: .welcome))
    }
    .dynamicTypeSize(.accessibility3)
}
#endif
