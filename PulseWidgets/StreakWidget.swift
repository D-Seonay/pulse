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
    @Environment(\.pulseTheme) private var theme

    var body: some View {
        content
            // La série et les pastilles de la semaine se retrouvent dans l'onglet Planning.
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
            let palette = PulsePalette.accent(for: theme)
            StreakWidgetSmallView(content: entry.content)
                .foregroundStyle(renderingMode == .fullColor ? Color(palette.accentInk) : .primary)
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
