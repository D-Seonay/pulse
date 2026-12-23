import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Titre et sous-titre d'un écran d'onboarding (`.ob-title`).
struct OnboardingTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.sm) {
            Text(title)
                .font(PulseFont.title(.title))
                .foregroundStyle(PulsePalette.text)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(PulsePalette.text2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Titre d'une section d'un écran (`.section-title`).
struct OnboardingSectionTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(PulsePalette.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Une ligne d'information : pastille d'icône, titre, détail (`.perm`).
struct OnboardingInfoRow: View {
    let systemImage: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: PulseSpacing.md) {
            IconChip(systemName: systemImage, tone: .accent)
            VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(PulsePalette.text)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Un champ du formulaire : son libellé au-dessus, sa saisie dans un cadre (`.field`). Le contrôle porte le même libellé
/// pour VoiceOver (champ, sélecteur ou groupe de pilules) : le titre visible n'est pas lu une seconde fois.
struct OnboardingField<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .pulseEyebrow()
                .accessibilityHidden(true)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Un sélecteur segmenté, qui devient un menu aux tailles d'accessibilité : ses segments tronqueraient leurs libellés.
private struct AdaptiveSegmentedPicker: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            content.pickerStyle(.menu)
        } else {
            content.pickerStyle(.segmented)
        }
    }
}

extension View {
    /// Segmenté, ou menu aux tailles d'accessibilité.
    func adaptiveSegmentedPicker() -> some View {
        modifier(AdaptiveSegmentedPicker())
    }

    /// Le cadre d'une saisie : fond `surface`, bord `line`.
    func onboardingInput() -> some View {
        let shape = RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous)
        return padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(PulsePalette.surface, in: shape)
            .overlay(shape.strokeBorder(PulsePalette.line))
    }
}

extension OnboardingModel {
    /// Un champ du profil lu comme optionnel pour `ChoicePills` ; une valeur `nil` écrite est ignorée.
    func optionalBinding<Value>(_ keyPath: WritableKeyPath<UserProfile, Value>) -> Binding<Value?> {
        Binding(
            get: { self.profile[keyPath: keyPath] },
            set: { newValue in
                if let newValue { self.profile[keyPath: keyPath] = newValue }
            }
        )
    }
}

/// Le squelette d'un écran : contenu défilant, pied collé en bas avec le bouton principal et le message d'erreur. Aux tailles
/// d'accessibilité le pied descend à la fin du contenu : collé, il occuperait la moitié de l'écran sans défiler.
struct OnboardingScreen<Content: View, Footer: View>: View {
    let errorMessage: String?
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The sticky footer rides on top of the keyboard, where the keyboard's own « OK » button lands on « Continuer »: it steps
    /// aside while the keyboard is up.
    @State private var keyboardIsVisible = false
    /// Once the screen's opening cascade is over, blocks that show up later (an answer revealing a section, an error) appear
    /// at once instead of waiting for their rank.
    @State private var entranceIsOver = false

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                scroll(footerInside: true)
            } else {
                scroll(footerInside: false)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if !keyboardIsVisible {
                            footerBlock
                                .padding(.horizontal, PulseMetrics.spacing)
                                .padding(.top, 14)
                                .padding(.bottom, PulseSpacing.sm)
                                .background(fade)
                        }
                    }
            }
        }
        .pulseAnnounceError(errorMessage)
        .task {
            try? await Task.sleep(for: .seconds(1))
            entranceIsOver = true
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardIsVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardIsVisible = false
        }
        #endif
    }

    private func scroll(footerInside: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // Each block rises into place after the one above it; the footer, with the main action, never waits.
                Group(subviews: content) { blocks in
                    ForEach(Array(blocks.enumerated()), id: \.element.id) { order, block in
                        block.pulseEntrance(order: order, isEnabled: !entranceIsOver)
                    }
                }
                if footerInside { footerBlock }
            }
            .padding(.horizontal, PulseMetrics.spacing)
            .padding(.top, 18)
            .padding(.bottom, PulseSpacing.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private var footerBlock: some View {
        VStack(spacing: 10) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            footer
        }
    }

    private var fade: some View {
        LinearGradient(
            stops: [.init(color: .clear, location: 0), .init(color: PulsePalette.background, location: 0.3)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// Un bouton dont l'action est asynchrone : pendant l'action, il montre un indicateur et passe inactif, une seconde touche est
/// ignorée.
struct OnboardingButton<Style: ButtonStyle>: View {
    let title: String
    let identifier: String
    let style: Style
    let action: @MainActor () async -> Void
    @State private var isRunning = false
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        Button {
            guard !isRunning else { return }
            isRunning = true
            Task {
                await action()
                isRunning = false
            }
        } label: {
            HStack(spacing: PulseSpacing.sm) {
                if isRunning {
                    ProgressView()
                        .tint(spinnerColor)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
        }
        .buttonStyle(style)
        .disabled(isRunning)
        .accessibilityIdentifier(identifier)
    }

    /// L'encre du bouton : celle de l'accent sur le bouton principal, le texte ailleurs.
    private var spinnerColor: Color {
        style is PrimaryButtonStyle ? Color(PulsePalette.accent(for: theme).accentInk) : PulsePalette.text
    }
}

/// Une carte de choix unique : titre, détail, coche (`.opt`). La sélectionnée se reconnaît à sa coche
/// (`OnboardingSelectionMark`), comme les modèles de l'écran « Ton programme ».
struct OnboardingOptionCard: View {
    let systemImage: String
    let title: String
    let detail: String
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        let shape = RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous)
        Button {
            guard !isSelected else { return }
            action()
            PulseHaptics.selection()
        } label: {
            HStack(spacing: PulseSpacing.md) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color(palette.accent) : PulsePalette.text2)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(PulsePalette.text)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
                Spacer(minLength: 0)
                OnboardingSelectionMark(isSelected: isSelected)
            }
            .padding(.horizontal, PulseMetrics.spacing)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PulsePalette.surface, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// La marque d'un choix unique, la même sur tout l'onboarding : une coche pleine d'accent quand le choix est pris, un rond vide
/// sinon. La forme dit la sélection sans compter sur la couleur ; VoiceOver l'entend par le trait `isSelected` du bouton.
struct OnboardingSelectionMark: View {
    let isSelected: Bool
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(isSelected ? Color(PulsePalette.accent(for: theme).accent) : PulsePalette.muted)
            .accessibilityHidden(true)
    }
}
