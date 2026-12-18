import AppIntents
import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetFeature
import WidgetKit

/// Le widget « Séance du jour » : moyen sur l'accueil, rectangulaire et en ligne sur l'écran verrouillé.
/// Sur le moyen, « Démarrer » est un vrai bouton : il lance l'intention du contrôle du Centre de contrôle
/// (`LaunchTodaySessionIntent`), qui ouvre Pulse sur `start-session` et lance la séance (ou rouvre celle en cours). Le reste du
/// widget ouvre l'accueil.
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

    /// Une flèche de rechargement tant que la séance n'est pas chargée, puis le lit ou l'haltère.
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

#Preview("Moyen Séance", as: .systemMedium) {
    TodaySessionWidget()
} timeline: {
    TodaySessionEntry(date: .now, content: .sample(at: .now, calendar: .current))
    // Sans séance prête : une ligne « Ouvrir Pulse » à la place du bouton.
    TodaySessionEntry(date: .now, content: .make(snapshot: nil, at: .now, calendar: .current))
}

#Preview("Rectangulaire Séance", as: .accessoryRectangular) {
    TodaySessionWidget()
} timeline: {
    TodaySessionEntry(date: .now, content: .sample(at: .now, calendar: .current))
}

#Preview("En ligne Séance", as: .accessoryInline) {
    TodaySessionWidget()
} timeline: {
    TodaySessionEntry(date: .now, content: .sample(at: .now, calendar: .current))
}
