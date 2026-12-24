import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Title and subtitle of an onboarding screen (`.ob-title`).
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

/// Title of a section of a screen (`.section-title`).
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

/// An information row: icon pill, title, detail (`.perm`).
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

/// A form field: its label above, its input in a frame (`.field`). The control carries the same label for VoiceOver (field,
/// picker or group of pills): the visible title is not read a second time.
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

/// A segmented picker, which becomes a menu at accessibility sizes: its segments would truncate their labels.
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
    /// Segmented, or menu at accessibility sizes.
    func adaptiveSegmentedPicker() -> some View {
        modifier(AdaptiveSegmentedPicker())
    }

    /// The frame of an input: `surface` background, `line` border.
    func onboardingInput() -> some View {
        let shape = RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous)
        return padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(PulsePalette.surface, in: shape)
            .overlay(shape.strokeBorder(PulsePalette.line))
    }
}

extension OnboardingModel {
    /// A profile field read as optional for `ChoicePills`; a `nil` value written is ignored.
    func optionalBinding<Value>(_ keyPath: WritableKeyPath<UserProfile, Value>) -> Binding<Value?> {
        Binding(
            get: { self.profile[keyPath: keyPath] },
            set: { newValue in
                if let newValue { self.profile[keyPath: keyPath] = newValue }
            }
        )
    }
}

/// The skeleton of a screen: scrolling content, footer pinned at the bottom with the main button and the error message. At
/// accessibility sizes the footer moves to the end of the content: pinned, it would take half the screen without scrolling.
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

/// A button whose action is asynchronous: during the action it shows an indicator and goes inactive, a second tap is
/// ignored.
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

    /// The ink of the button: the accent's on the main button, the text's elsewhere.
    private var spinnerColor: Color {
        style is PrimaryButtonStyle ? Color(PulsePalette.accent(for: theme).accentInk) : PulsePalette.text
    }
}

/// A single-choice card: title, detail, check (`.opt`). The selected one is recognized by its check
/// (`OnboardingSelectionMark`), like the templates on the « Ton programme » screen.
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

/// The mark of a single choice, the same across onboarding: a filled accent check when the choice is taken, an empty circle
/// otherwise. The shape says the selection without relying on color; VoiceOver hears it through the button's `isSelected` trait.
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
