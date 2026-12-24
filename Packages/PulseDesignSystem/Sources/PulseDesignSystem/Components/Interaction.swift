import PulseDomain
import SwiftUI

// MARK: - Touch feedback

/// The style of cards and rows that are tapped: they sink slightly and a haptic tick confirms the touch.
/// To use instead of `.plain` on a `Button` or a `NavigationLink` that carries a card.
public struct PressableButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PressableBody(configuration: configuration)
    }
}

private struct PressableBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            // When disabled, the card fades like the other controls: it shows that it will not open.
            .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1) : PulseMetrics.disabledOpacity)
            .pulseAnimation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

// MARK: - Pastille d'action

/// A small action as a pill (« Lancer », « + Nouvelle », « Mon programme »): `prominent` fills it with the accent, otherwise
/// it is outlined by a hairline. Target at least 44 pt tall. It is also the body of the choice pills (`ChoicePills`,
/// `ScalePills`): a single pill in the app, the selection being the filled pill.
public struct PillButtonStyle: ButtonStyle {
    private let prominent: Bool
    /// The visual height: 36 for an action, 44 for a choice pill. The target is always at least 44 pt.
    private let height: CGFloat
    /// True in a scale: the pill takes its share of the line instead of the width of its text.
    private let fillsWidth: Bool
    /// False for a choice pill, which already confirms the selection with its own haptic feedback.
    private let pressFeedback: Bool

    public init(prominent: Bool = false) {
        self.init(prominent: prominent, height: 36, fillsWidth: false, pressFeedback: true)
    }

    init(prominent: Bool, height: CGFloat, fillsWidth: Bool, pressFeedback: Bool) {
        self.prominent = prominent
        self.height = height
        self.fillsWidth = fillsWidth
        self.pressFeedback = pressFeedback
    }

    public func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, prominent: prominent, height: height, fillsWidth: fillsWidth,
                 pressFeedback: pressFeedback)
    }
}

private struct PillBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    let height: CGFloat
    let fillsWidth: Bool
    let pressFeedback: Bool
    @Environment(\.pulseTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        configuration.label
            .font(.subheadline.weight(.semibold))
            // Never truncated: the text wraps when room is short, and the pill grows in height.
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(prominent ? Color(palette.accentInk) : PulsePalette.text)
            .padding(.horizontal, fillsWidth ? 0 : PulseSpacing.lg)
            .frame(minWidth: PulseMetrics.minTapTarget, maxWidth: fillsWidth ? .infinity : nil, minHeight: height)
            .background {
                if prominent {
                    Capsule().fill(Color(palette.accent))
                } else {
                    Capsule().strokeBorder(PulsePalette.strokeStrong, lineWidth: 1)
                }
            }
            // Shorter than 44 pt visually, the pill keeps a 44 pt target.
            .padding(.vertical, max(0, (PulseMetrics.minTapTarget - height) / 2))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(isEnabled ? 1 : PulseMetrics.disabledOpacity)
            .pulseAnimation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in
                pressFeedback && pressed
            }
    }
}

// MARK: - Icon chip

/// The icon of a tile or a row, in a circle. `.neutral`: outlined by a hairline; `.accent`: on the theme's soft accent;
/// `.inverted`: filled with ink, the icon cut out.
public struct IconChip: View {
    public enum Tone: Sendable {
        case neutral
        case accent
        case inverted
    }

    private let systemName: String
    private let tone: Tone
    private let baseSize: CGFloat
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 40
    @Environment(\.pulseTheme) private var theme

    public init(systemName: String, tone: Tone = .neutral, size: CGFloat = 40) {
        self.systemName = systemName
        self.tone = tone
        baseSize = size
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    /// The circle follows Dynamic Type, without exceeding twice its base size: beyond that, it would eat the row.
    private var size: CGFloat {
        min(scaledSize, baseSize * 2)
    }

    public var body: some View {
        let palette = PulsePalette.accent(for: theme)
        Image(systemName: systemName)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(foreground(palette))
            .frame(width: size, height: size)
            .background {
                switch tone {
                case .neutral: Circle().strokeBorder(PulsePalette.stroke, lineWidth: 1)
                case .accent: Circle().fill(palette.soft)
                case .inverted: Circle().fill(PulsePalette.ink)
                }
            }
            .accessibilityHidden(true)
    }

    private func foreground(_ palette: AccentPalette) -> Color {
        switch tone {
        case .neutral: PulsePalette.text
        case .accent: Color(palette.accent)
        case .inverted: PulsePalette.page
        }
    }
}

// MARK: - Section header

/// The title of a section (« Mes routines », « Les signaux ») and, on the right, its actions. The actions move below the
/// title as soon as they no longer fit beside it (larger text, narrow screen): they are never truncated.
public struct PulseSectionHeader<Actions: View>: View {
    private let title: String
    private let actions: Actions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At accessibility sizes, the actions stack under the title instead of squeezing side by side.
    nonisolated static func stacksActions(accessibilitySize: Bool) -> Bool {
        accessibilitySize
    }

    public init(_ title: String, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.actions = actions()
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }

    @ViewBuilder
    private var content: some View {
        if Self.stacksActions(accessibilitySize: dynamicTypeSize.isAccessibilitySize) {
            VStack(alignment: .leading, spacing: 6) {
                titleText
                VStack(alignment: .leading, spacing: 8) { actions }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    titleText
                    Spacer(minLength: 8)
                    HStack(spacing: 8) { actions }
                }
                VStack(alignment: .leading, spacing: 6) {
                    titleText
                    HStack(spacing: 8) { actions }
                }
            }
        }
    }

    private var titleText: some View {
        Text(title)
            .font(PulseFont.title(.title3, weight: .semibold))
            .foregroundStyle(PulsePalette.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

public extension PulseSectionHeader where Actions == EmptyView {
    init(_ title: String) {
        self.init(title) { EmptyView() }
    }
}

// MARK: - Row

/// An entry row: icon chip, title, detail, and a chevron when it leads elsewhere. Its card is included: to place in a
/// `Button` or a `NavigationLink` styled `PressableButtonStyle`.
public struct PulseRow<Trailing: View>: View {
    private let systemImage: String
    private let iconTone: IconChip.Tone
    private let title: String
    private let detail: String?
    private let trailing: Trailing

    public init(systemImage: String, iconTone: IconChip.Tone = .neutral, title: String, detail: String? = nil,
                @ViewBuilder trailing: () -> Trailing) {
        self.systemImage = systemImage
        self.iconTone = iconTone
        self.title = title
        self.detail = detail
        self.trailing = trailing()
    }

    public var body: some View {
        ObsidianCard {
            HStack(spacing: 14) {
                IconChip(systemName: systemImage, tone: iconTone)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }
}

public extension PulseRow where Trailing == RowChevron {
    /// A row that leads to another screen: chevron on the right.
    init(systemImage: String, iconTone: IconChip.Tone = .neutral, title: String, detail: String? = nil) {
        self.init(systemImage: systemImage, iconTone: iconTone, title: title, detail: detail) { RowChevron() }
    }
}

/// The chevron of a row that leads elsewhere.
public struct RowChevron: View {
    public init() {}

    public var body: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PulsePalette.muted)
            .accessibilityHidden(true)
    }
}

// MARK: - Docked action bar

public extension View {
    /// Docks the screen's primary action at the bottom, under the thumb, in a glass bar that lets the content scroll behind it.
    /// Nothing is docked when `isPresented` is false.
    func pulseDockedAction(isPresented: Bool = true, @ViewBuilder _ action: () -> some View) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if isPresented {
                DockedActionBar(content: action())
                    .pulseTransition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

private struct DockedActionBar<Content: View>: View {
    let content: Content

    var body: some View {
        GlassEffectContainer {
            content
                .padding(6)
                .glassEffect(.regular, in: Capsule())
        }
        .padding(.horizontal, PulseMetrics.spacing)
        .padding(.bottom, 8)
    }
}

#Preview("Accessibilité 3") {
    VStack(alignment: .leading, spacing: 14) {
        PulseSectionHeader("Mes routines") {
            Button("Mon programme") {}.buttonStyle(PillButtonStyle())
            Button("+ Nouvelle") {}.buttonStyle(PillButtonStyle(prominent: true))
        }
        PulseRow(systemImage: "book.closed", title: "Bibliothèque d'exercices", detail: "Fiches et consignes")
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(PulsePalette.background)
    .dynamicTypeSize(.accessibility3)
}

#Preview("Composants d'interaction") {
    ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            PulseSectionHeader("Mes routines") {
                Button("Mon programme") {}.buttonStyle(PillButtonStyle())
                Button("+ Nouvelle") {}.buttonStyle(PillButtonStyle(prominent: true))
            }
            Button {} label: {
                PulseRow(systemImage: "book.closed", title: "Bibliothèque d'exercices", detail: "Fiches et consignes")
            }
            .buttonStyle(PressableButtonStyle())
            HStack {
                IconChip(systemName: "dumbbell.fill")
                IconChip(systemName: "figure.run", tone: .accent)
                IconChip(systemName: "bolt.fill", tone: .inverted)
            }
        }
        .padding()
    }
    .background(PulsePalette.background)
    .pulseDockedAction {
        Button("Démarrer") {}.buttonStyle(PrimaryButtonStyle())
    }
}
