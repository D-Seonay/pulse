import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetFeature
import WidgetKit

/// The « Récupération » widget: small on the Home Screen, circular and inline on the Lock Screen.
struct RecoveryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: RecoveryWidgetContent.kind, provider: RecoveryTimelineProvider()) { entry in
            RecoveryWidgetEntryView(entry: entry)
                .environment(\.pulseTheme, entry.theme)
        }
        .configurationDisplayName(RecoveryWidgetContent.displayName)
        .description(RecoveryWidgetContent.summary)
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline])
    }
}

private struct RecoveryWidgetEntryView: View {
    let entry: RecoveryEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        content
            .widgetURL(AppLink.today.url)
            .containerBackground(for: .widget) { background.pulseAppearance(for: family) }
            .pulseAppearance(for: family)
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            // The gauge is the whole widget: it carries the accent tint.
            RecoveryWidgetCircularView(content: entry.content)
                .widgetAccentable()
        case .accessoryInline:
            Label(entry.content.inlineText, systemImage: "heart.fill")
                .accessibilityLabel(entry.content.accessibilityLabel)
        default:
            // Ink on the opal background in color; in monochrome (Sleep Focus at night), the system tints by luminance.
            // The text stays in the default (light) group: a dark tint chosen by the user does not erase it.
            RecoveryWidgetSmallView(content: entry.content)
                .foregroundStyle(renderingMode == .fullColor ? PulsePalette.opalInk : .primary)
        }
    }

    @ViewBuilder private var background: some View {
        switch family {
        case .systemSmall: PulsePalette.opal
        case .accessoryCircular: AccessoryWidgetBackground()
        default: Color.clear
        }
    }
}

#Preview("Petit", as: .systemSmall) {
    RecoveryWidget()
} timeline: {
    RecoveryEntry(date: .now, content: .sample(at: .now, calendar: .current))
}

#Preview("Circulaire", as: .accessoryCircular) {
    RecoveryWidget()
} timeline: {
    RecoveryEntry(date: .now, content: .sample(at: .now, calendar: .current))
}

#Preview("En ligne", as: .accessoryInline) {
    RecoveryWidget()
} timeline: {
    RecoveryEntry(date: .now, content: .sample(at: .now, calendar: .current))
}
