import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetKit

/// The small home-screen widget for consistency (mock-up `ios-accueil`): flame, number of weeks, the week's dots with their
/// weekday initials, and progress as « 3 sur 5 cette semaine ».
/// Tout suit le `foregroundStyle` de l'environnement, points compris : l'extension pose l'encre du thème sur le dégradé, et le
/// premier plan du système en mode teinté, transparent ou en veille. Le nombre et les points vont dans le groupe d'accent.
public struct StreakWidgetSmallView: View {
    private let content: StreakWidgetContent

    public init(content: StreakWidgetContent) {
        self.content = content
    }

    public var body: some View {
        StreakWidgetSmallViewBody(content: content)
            .dynamicTypeSize(...WidgetTypeCap.streakSmall)
    }
}

/// Le contenu de la vue, plafonné par `StreakWidgetSmallView` : ses `@ScaledMetric` lisent la taille déjà plafonnée.
struct StreakWidgetSmallViewBody: View {
    let content: StreakWidgetContent

    /// L'anneau d'un jour à venir et le tiret du repos, à l'encre du premier plan (`.foreground`, jamais `Color.primary`, qui
    /// ignorerait l'encre posée par l'extension) : 3,5:1 et plus d'un bout à l'autre du dégradé, dans les deux apparences.
    private static let upcomingRingOpacity = 0.6
    private static let restDashOpacity = 0.6
    /// Le jour même : un disque pâle sous son anneau plein.
    private static let todayFillOpacity = 0.35

    @ScaledMetric(relativeTo: .caption) private var headerSize = 12
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 44
    @ScaledMetric(relativeTo: .footnote) private var unitSize = 13
    @ScaledMetric(relativeTo: .caption) private var footerSize = 12
    @ScaledMetric(relativeTo: .caption2) private var letterSize = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 4)
            streakNumber
                .widgetAccentable()
            Spacer(minLength: 8)
            weekDots
                .widgetAccentable()
            Spacer(minLength: 4)
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }

    private var header: some View {
        Label {
            Text(StreakWidgetContent.displayName)
        } icon: {
            Image(systemName: "flame.fill")
        }
        .font(.system(size: headerSize, weight: .bold))
        .opacity(0.85)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private var streakNumber: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: content.weeksText)
                .font(.system(size: numberSize, weight: .light).monospacedDigit())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if content.isReady {
                Text(String(localized: "semaines", bundle: .module))
                    .font(.system(size: unitSize, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    private var weekDots: some View {
        HStack(spacing: 5) {
            ForEach(Array(content.weekDays.enumerated()), id: \.offset) { index, state in
                VStack(spacing: 2) {
                    dot(for: state)
                    if index < content.weekLetters.count {
                        Text(content.weekLetters[index])
                            .font(.system(size: letterSize, weight: .semibold))
                            .opacity(state == .today ? 1 : 0.7)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func dot(for state: StreakWidgetContent.DayState) -> some View {
        switch state {
        case .completed:
            Circle()
                .fill(.foreground)
                .frame(width: 14, height: 14)
        case .today:
            ZStack {
                Circle()
                    .fill(.foreground)
                    .opacity(Self.todayFillOpacity)
                Circle()
                    .strokeBorder(.foreground, lineWidth: 2)
            }
            .frame(width: 14, height: 14)
        case .upcoming:
            Circle()
                .strokeBorder(.foreground, lineWidth: 1.5)
                .opacity(Self.upcomingRingOpacity)
                .frame(width: 14, height: 14)
        case .rest:
            // A dash on its own: inside a ring it looked like an upcoming day.
            Rectangle()
                .fill(.foreground)
                .opacity(Self.restDashOpacity)
                .frame(width: 8, height: 2)
                .frame(width: 14, height: 14)
        }
    }

    private var footer: some View {
        Text(content.subtitle)
            .font(.system(size: footerSize, weight: .bold))
            .opacity(0.9)
            .lineLimit(2)
            .minimumScaleFactor(0.75)
    }
}

#Preview("Petit Streak Widget") {
    let amber = PulsePalette.accent(for: .amber)
    StreakWidgetSmallView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .foregroundStyle(Color(amber.accentInk))
        .padding(16)
        .frame(width: 158, height: 158)
        .background(
            LinearGradient(
                colors: [Color(amber.accent2), Color(amber.accent)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .padding()
}

// Le premier plan du système, sans le dégradé : ce que l'extension pose en StandBy, teinté ou transparent.
#Preview("Petit Streak Widget, monochrome sans fond") {
    StreakWidgetSmallView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .foregroundStyle(.primary)
        .padding(16)
        .frame(width: 158, height: 158)
        .background(.black)
        .environment(\.colorScheme, .dark)
}

#Preview("Petit Streak Widget, accessibilité 3") {
    let amber = PulsePalette.accent(for: .amber)
    StreakWidgetSmallView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .dynamicTypeSize(.accessibility3)
        .foregroundStyle(Color(amber.accentInk))
        .padding(16)
        .frame(width: 158, height: 158)
        .background(
            LinearGradient(
                colors: [Color(amber.accent2), Color(amber.accent)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .padding()
}
