import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetFeature
import WidgetKit

/// The large « Cette semaine » widget: planning, today's session, training load and tomorrow's session.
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
            // The week's planning opens on the Planning tab.
            .widgetURL(AppLink.planning.url)
            .containerBackground(for: .widget) {
                PulsePalette.surface
                    .pulseAppearance(for: .systemLarge)
            }
            // The only family is the large Home Screen widget: in the app's appearance, like the others.
            .pulseAppearance(for: .systemLarge)
    }
}

#Preview("Grand Semaine", as: .systemLarge) {
    WeekWidget()
} timeline: {
    WeekEntry(date: .now, content: .sample(at: .now, calendar: .current))
}
