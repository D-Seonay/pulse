import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetFeature
import WidgetKit

/// The « Régularité » (streak) widget: small on the home screen, circular and inline on the lock screen.
struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: StreakWidgetContent.kind, provider: StreakTimelineProvider()) { entry in
            StreakWidgetEntryView(entry: entry)
                .environment(\.pulseTheme, entry.theme)
        }
        .configurationDisplayName(StreakWidgetContent.displayName)
        .description(StreakWidgetContent.summary)
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline])
    }
}

private struct StreakWidgetEntryView: View {
    let entry: StreakEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        content
            // The streak and the week's dots open the Planning tab.
            .widgetURL(AppLink.planning.url)
            .containerBackground(for: .widget) { background.pulseAppearance(for: family) }
            .pulseAppearance(for: family)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            StreakWidgetCircularView(content: entry.content)
                .widgetAccentable()
        case .accessoryInline:
            Label(entry.content.inlineText, systemImage: "flame.fill")
                .accessibilityLabel(entry.content.accessibilityLabel)
        default:
            // The theme's ink on its gradient. Without the gradient (StandBy) or when tinted, this ink (black in dark mode) would fall on
            // black: the system foreground replaces it, week dots included.
            let palette = PulsePalette.accent(for: theme)
            let keepsInk = WidgetAppearancePolicy.keepsBackgroundInk(
                isFullColor: renderingMode == .fullColor,
                showsBackground: showsBackground
            )
            StreakWidgetSmallView(content: entry.content)
                .foregroundStyle(keepsInk ? AnyShapeStyle(Color(palette.accentInk)) : AnyShapeStyle(.primary))
        }
    }

    @ViewBuilder
    private var background: some View {
        switch family {
        case .systemSmall:
            let palette = PulsePalette.accent(for: theme)
            LinearGradient(
                colors: [Color(palette.accent2), Color(palette.accent)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .accessoryCircular:
            AccessoryWidgetBackground()
        default:
            Color.clear
        }
    }
}

#Preview("Petit Streak", as: .systemSmall) {
    StreakWidget()
} timeline: {
    StreakEntry(date: .now, content: .sample(at: .now, calendar: .current))
}

#Preview("Circulaire Streak", as: .accessoryCircular) {
    StreakWidget()
} timeline: {
    StreakEntry(date: .now, content: .sample(at: .now, calendar: .current))
}

#Preview("En ligne Streak", as: .accessoryInline) {
    StreakWidget()
} timeline: {
    StreakEntry(date: .now, content: .sample(at: .now, calendar: .current))
}
