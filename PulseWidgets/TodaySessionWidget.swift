import AppIntents
import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetFeature
import WidgetKit

/// The « Séance du jour » widget: medium on the Home Screen, rectangular and inline on the Lock Screen.
/// On the medium one, « Démarrer » is a real button: it runs the Control Center control intent
/// (`LaunchTodaySessionIntent`), which opens Pulse on `start-session` and starts the session (or reopens the one in progress). The rest
/// of the widget opens the Today tab.
struct TodaySessionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodaySessionWidgetContent.kind, provider: TodaySessionTimelineProvider()) { entry in
            TodaySessionWidgetEntryView(entry: entry)
                .environment(\.pulseTheme, entry.theme)
        }
        .configurationDisplayName(TodaySessionWidgetContent.displayName)
        .description(TodaySessionWidgetContent.summary)
        .supportedFamilies([.systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

private struct TodaySessionWidgetEntryView: View {
    let entry: TodaySessionEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(AppLink.today.url)
            .containerBackground(for: .widget) { background.pulseAppearance(for: family) }
            .pulseAppearance(for: family)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryRectangular:
            TodaySessionWidgetRectangularView(content: entry.content)
        case .accessoryInline:
            Label(entry.content.inlineText, systemImage: inlineIcon)
                .accessibilityLabel(entry.content.accessibilityLabel)
        default:
            TodaySessionWidgetMediumView(content: entry.content) { label in
                Button(intent: LaunchTodaySessionIntent()) {
                    label
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// A reload arrow while the session is not loaded, then the bed or the dumbbell.
    private var inlineIcon: String {
        guard entry.content.isReady else { return "arrow.clockwise" }
        return entry.content.isRest ? "bed.double.fill" : "dumbbell.fill"
    }

    @ViewBuilder
    private var background: some View {
        switch family {
        case .systemMedium:
            PulsePalette.surface
        case .accessoryRectangular:
            AccessoryWidgetBackground()
        default:
            Color.clear
        }
    }
}

#Preview("Medium Session", as: .systemMedium) {
    TodaySessionWidget()
} timeline: {
    TodaySessionEntry(date: .now, content: .sample(at: .now, calendar: .current))
    // With no session ready: an « Ouvrir Pulse » line in place of the button.
    TodaySessionEntry(date: .now, content: .make(snapshot: nil, at: .now, calendar: .current))
}

#Preview("Rectangular Session", as: .accessoryRectangular) {
    TodaySessionWidget()
} timeline: {
    TodaySessionEntry(date: .now, content: .sample(at: .now, calendar: .current))
}

#Preview("Inline Session", as: .accessoryInline) {
    TodaySessionWidget()
} timeline: {
    TodaySessionEntry(date: .now, content: .sample(at: .now, calendar: .current))
}
