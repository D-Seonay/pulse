import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetKit

/// Le grand widget de l'écran d'accueil pour la semaine (maquette `ios-page2`) :
/// en-tête avec badge, rangée des 7 jours, carte séance du jour, jauge de charge et séance de demain.
/// En monochrome (`pulseMonochrome`), les bulles des jours perdent leurs aplats : un contour plein pour aujourd'hui, un disque
/// pâle pour un jour fait, un contour pâle pour les autres ; la barre de charge est celle de l'app (`LoadGaugeBar`).
public struct WeekWidgetLargeView: View {
    private let content: WeekWidgetContent

    public init(content: WeekWidgetContent) {
        self.content = content
    }

    public var body: some View {
        WeekWidgetLargeViewBody(content: content)
            .dynamicTypeSize(...WidgetTypeCap.weekLarge)
    }
}

/// Le contenu de la vue, plafonné par `WeekWidgetLargeView` : ses `@ScaledMetric` lisent la taille déjà plafonnée.
struct WeekWidgetLargeViewBody: View {
    /// L'ambiance choisie dans l'app, posée par l'extension.
    @Environment(\.pulseTheme) private var theme
    @Environment(\.pulseMonochrome) private var isMonochrome
    let content: WeekWidgetContent

    @ScaledMetric(relativeTo: .subheadline) private var titleSize = 15
    @ScaledMetric(relativeTo: .caption2) private var smallSize = 11
    @ScaledMetric(relativeTo: .caption) private var metaSize = 12
    @ScaledMetric(relativeTo: .caption) private var tomorrowSize = 12
    @ScaledMetric(relativeTo: .caption2) private var bubbleSize = 28

    var body: some View {
        // The blocks share the whole height: with fixed spacing they left about 90 pt empty at the bottom.
        VStack(alignment: .leading, spacing: 0) {
            headerRow
            Spacer(minLength: 8)
            daysRow
            Spacer(minLength: 8)
            divider
            Spacer(minLength: 8)
            todayBlock
            Spacer(minLength: 8)
            divider
            Spacer(minLength: 8)
            acwrBlock
            if content.showsTomorrow {
                Spacer(minLength: 8)
                tomorrowRow
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }

    private var ink: WidgetInk { WidgetInk(isMonochrome: isMonochrome) }
    private var palette: AccentPalette { PulsePalette.accent(for: theme) }

    private var headerRow: some View {
        HStack {
            Text(WeekWidgetContent.displayName)
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(ink.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer()
            Text(content.badgeText)
                .font(.system(size: smallSize, weight: .bold))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .foregroundStyle(ink.accent(palette))
                .background { WidgetPillBackground(palette: palette) }
                .widgetAccentable()
        }
    }

    private var daysRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(content.days.enumerated()), id: \.offset) { _, day in
                VStack(spacing: 5) {
                    Text(day.letter)
                        .font(.system(size: smallSize, weight: .semibold))
                        .foregroundStyle(ink.muted)
                    dayBubble(for: day)
                        .widgetAccentable(day.state == .today)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func dayBubble(for day: WeekWidgetContent.DayItem) -> some View {
        ZStack {
            bubbleBackground(for: day.state)
                .frame(width: bubbleSize, height: bubbleSize)
            Image(systemName: day.iconName)
                .font(.system(size: smallSize, weight: .bold))
                .foregroundStyle(bubbleIconStyle(for: day.state))
        }
    }

    /// La bulle d'un jour. En couleur pleine : l'accent pâle cerné d'accent pour aujourd'hui, la surface 2 sinon. En monochrome,
    /// sans aplat sous l'icône qui la noierait : contour plein pour aujourd'hui, disque pâle pour un jour fait, contour pâle sinon.
    @ViewBuilder
    private func bubbleBackground(for state: StreakWidgetContent.DayState) -> some View {
        switch (isMonochrome, state) {
        case (false, .today):
            Circle()
                .fill(palette.soft)
                .overlay(Circle().strokeBorder(Color(palette.accent), lineWidth: 1.5))
        case (false, _):
            Circle()
                .fill(PulsePalette.surface2)
        case (true, .today):
            Circle()
                .strokeBorder(.foreground, lineWidth: 1.5)
        case (true, .completed):
            Circle()
                .fill(.foreground)
                .opacity(0.2)
        case (true, _):
            Circle()
                .strokeBorder(.foreground, lineWidth: 1)
                .opacity(0.35)
        }
    }

    private func bubbleIconStyle(for state: StreakWidgetContent.DayState) -> AnyShapeStyle {
        switch state {
        case .today: ink.accent(palette)
        case .completed: ink.text
        case .upcoming, .rest: ink.muted
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(PulsePalette.line)
            .frame(height: 1)
    }

    private var todayBlock: some View {
        HStack(spacing: 12) {
            MuscleMapView(levels: content.todayMuscleLevels, label: content.todayTitle, height: 74)
                .environment(\.muscleMapFigure, content.muscleMapFigure)
                .frame(width: 72)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Aujourd'hui", bundle: .module))
                    .widgetEyebrow(ink)
                Text(content.todayTitle)
                    .font(.system(size: titleSize, weight: .bold))
                    .foregroundStyle(ink.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                Text(content.todayMeta)
                    .font(.system(size: metaSize))
                    .foregroundStyle(ink.text2)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    private var acwrBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(String(localized: "Charge 7 j / 28 j", bundle: .module))
                    .widgetEyebrow(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer()
                Text(content.acwrZoneText)
                    .font(.system(size: smallSize, weight: .bold))
                    .foregroundStyle(ink.zone(content.acwrZone))
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            LoadGaugeBar(ratio: content.hasRatio ? content.acwrRatio : nil, markerDiameter: 14)
                .widgetAccentable()
        }
    }

    private var tomorrowRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "figure.run")
                .font(.system(size: smallSize, weight: .bold))
                .foregroundStyle(ink.run)
            Text(content.tomorrowText)
                .font(.system(size: tomorrowSize))
                .foregroundStyle(ink.muted)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
        }
    }
}

#Preview("Grand Semaine") {
    WeekWidgetLargeView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .padding(16)
        .frame(width: 338, height: 338)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}

#Preview("Grand Semaine, monochrome") {
    WeekWidgetLargeView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .environment(\.pulseMonochrome, true)
        .padding(16)
        .frame(width: 338, height: 338)
        .background(.black)
        .environment(\.colorScheme, .dark)
}

#Preview("Grand Semaine, accessibilité 3") {
    WeekWidgetLargeView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .dynamicTypeSize(.accessibility3)
        .padding(16)
        .frame(width: 338, height: 338)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}
