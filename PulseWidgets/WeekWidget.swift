import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetFeature
import WidgetKit

/// Le grand widget « Cette semaine » : planning, séance du jour, charge d'entraînement et séance de demain.
struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WeekWidgetContent.kind, provider: WeekTimelineProvider()) { entry in
            WeekWidgetEntryView(entry: entry)
                .environment(\.pulseTheme, entry.theme)
        }
        .configurationDisplayName(WeekWidgetContent.displayName)
        .description(WeekWidgetContent.summary)
        .supportedFamilies([.systemLarge])
    }
}

private struct WeekWidgetEntryView: View {
    let entry: WeekEntry

    var body: some View {
        WeekWidgetLargeView(content: entry.content)
            // Le planning de la semaine s'ouvre sur l'onglet Planning.
            .widgetURL(AppLink.planning.url)
            .containerBackground(for: .widget) {
                PulsePalette.surface
                    .pulseAppearance(for: .systemLarge)
            }
            // Le seul format est le grand widget de l'écran d'accueil : dans l'apparence de l'app, comme les autres.
            .pulseAppearance(for: .systemLarge)
    }
}

#Preview("Grand Semaine", as: .systemLarge) {
    WeekWidget()
} timeline: {
    WeekEntry(date: .now, content: .sample(at: .now, calendar: .current))
}
