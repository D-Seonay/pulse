import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetKit

/// The medium Home Screen widget for today's session (mock-up `ios-accueil`):
/// muscle map, session title, adjusted badge, metadata and action.
/// When there is a session to start (`startsSession`), the action is a real button: `startButton` wraps the label
/// (`TodaySessionStartLabel`) in a `Button(intent:)` of the extension, which the package does not know. Otherwise, an « Ouvrir
/// Pulse » row with no button look: the whole widget opens the app.
public struct TodaySessionWidgetMediumView<StartButton: View>: View {
    private let content: TodaySessionWidgetContent
    private let startButton: (TodaySessionStartLabel) -> StartButton

    public init(
        content: TodaySessionWidgetContent,
        @ViewBuilder startButton: @escaping (TodaySessionStartLabel) -> StartButton
    ) {
        self.content = content
        self.startButton = startButton
    }

    public var body: some View {
        TodaySessionWidgetMediumViewBody(content: content, startButton: startButton)
            .dynamicTypeSize(...WidgetTypeCap.sessionMedium)
    }
}

public extension TodaySessionWidgetMediumView where StartButton == TodaySessionStartLabel {
    /// The label alone, with no button: for previews.
    init(content: TodaySessionWidgetContent) {
        self.init(content: content) { $0 }
    }
}

/// The label of the « Démarrer » button: a capsule filled with the accent in solid color. In monochrome (tinted, clear
/// or sleep widget), an outlined capsule: the text would get lost in the fill, flattened to the same tint as itself.
public struct TodaySessionStartLabel: View {
    let text: String

    @Environment(\.pulseTheme) private var theme
    @Environment(\.pulseMonochrome) private var isMonochrome
    @ScaledMetric(relativeTo: .caption) private var textSize = 12.5
    @ScaledMetric(relativeTo: .caption2) private var iconSize = 11

    public var body: some View {
        let palette = PulsePalette.accent(for: theme)
        HStack(spacing: 6) {
            Image(systemName: "play.fill")
                .font(.system(size: iconSize, weight: .bold))
            Text(text)
                .font(.system(size: textSize, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 30)
        .foregroundStyle(isMonochrome ? AnyShapeStyle(.primary) : AnyShapeStyle(Color(palette.accentInk)))
        .background {
            if isMonochrome {
                Capsule()
                    .strokeBorder(.foreground, lineWidth: 1.5)
            } else {
                Capsule()
                    .fill(Color(palette.accent))
            }
        }
        .contentShape(Capsule())
        .widgetAccentable()
    }
}

/// The content of the view, capped by `TodaySessionWidgetMediumView`: its `@ScaledMetric` values read the already capped size.
struct TodaySessionWidgetMediumViewBody<StartButton: View>: View {
    /// The mood chosen in the app, set by the extension.
    @Environment(\.pulseTheme) private var theme
    @Environment(\.pulseMonochrome) private var isMonochrome
    let content: TodaySessionWidgetContent
    let startButton: (TodaySessionStartLabel) -> StartButton

    @ScaledMetric(relativeTo: .body) private var restIconSize = 26
    @ScaledMetric(relativeTo: .headline) private var titleSize = 16
    @ScaledMetric(relativeTo: .caption) private var metaSize = 12
    @ScaledMetric(relativeTo: .caption2) private var tagSize = 11
    @ScaledMetric(relativeTo: .caption) private var openSize = 12.5

    var body: some View {
        HStack(spacing: 14) {
            muscleMap
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                summary
                Spacer(minLength: 2)
                action
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // VoiceOver reads the session as one block, then reaches the « Démarrer » button separately.
        .accessibilityElement(children: .contain)
    }

    private var ink: WidgetInk { WidgetInk(isMonochrome: isMonochrome) }

    @ViewBuilder
    private var muscleMap: some View {
        if !content.muscleLevels.isEmpty {
            MuscleMapView(levels: content.muscleLevels, label: content.title, height: 98)
                .environment(\.muscleMapFigure, content.muscleMapFigure)
                .frame(width: 88)
        } else {
            ZStack {
                restDisc
                    .frame(width: 64, height: 64)
                // With no session loaded, a reload arrow rather than the bed of the rest day.
                Image(systemName: content.isReady ? "bed.double.fill" : "arrow.clockwise")
                    .font(.system(size: restIconSize))
                    .foregroundStyle(ink.muted)
            }
            .frame(width: 88)
        }
    }

    /// The disc under the rest icon: surface 2 in solid color, a pale outline in monochrome.
    @ViewBuilder
    private var restDisc: some View {
        if isMonochrome {
            Circle()
                .strokeBorder(.foreground, lineWidth: 1)
                .opacity(0.4)
        } else {
            Circle()
                .fill(PulsePalette.surface2)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            headerRow
            Text(content.title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(ink.text)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Text(content.metaText)
                .font(.system(size: metaSize))
                .foregroundStyle(ink.text2)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Text(TodaySessionWidgetContent.displayName)
                .widgetEyebrow(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if content.isAdjusted {
                adjustedTag
            }
        }
    }

    private var adjustedTag: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles")
            // The same flag reads « allégée » on the lock screen, the week and recovery widgets: one word everywhere.
            Text(String(localized: "Allégée", bundle: .module))
        }
        .font(.system(size: tagSize, weight: .bold))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .foregroundStyle(ink.accent(PulsePalette.accent(for: theme)))
        .background { WidgetPillBackground(palette: PulsePalette.accent(for: theme)) }
        .widgetAccentable()
    }

    /// The real button when there is a session to start; otherwise a row that says what the tap does: open the app.
    @ViewBuilder
    private var action: some View {
        if content.startsSession {
            startButton(TodaySessionStartLabel(text: content.actionText))
        } else {
            Label(content.actionText, systemImage: "arrow.up.forward.app")
                .font(.system(size: openSize, weight: .semibold))
                .foregroundStyle(ink.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(minHeight: 30, alignment: .leading)
                .accessibilityHidden(true)
        }
    }
}

#Preview("Medium Today's session") {
    TodaySessionWidgetMediumView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .padding(16)
        .frame(width: 338, height: 158)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}

#Preview("Medium Today's session, monochrome") {
    TodaySessionWidgetMediumView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .environment(\.pulseMonochrome, true)
        .padding(16)
        .frame(width: 338, height: 158)
        .background(.black)
        .environment(\.colorScheme, .dark)
}

#Preview("Medium Today's session, not ready yet") {
    TodaySessionWidgetMediumView(content: .make(snapshot: nil, at: Date(), calendar: Calendar(identifier: .gregorian)))
        .padding(16)
        .frame(width: 338, height: 158)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}

#Preview("Medium Today's session, accessibility 3") {
    TodaySessionWidgetMediumView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .dynamicTypeSize(.accessibility3)
        .padding(16)
        .frame(width: 338, height: 158)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}
