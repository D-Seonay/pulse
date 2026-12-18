import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The small home-screen widget for consistency (mock-up `ios-accueil`): flame, number of weeks, the week's dots with their
/// weekday initials, and progress as « 3 sur 5 cette semaine ».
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

    /// The upcoming ring and the rest dash must reach at least 3:1 on the gradient, in both appearances (measured with the
    /// widget ink on the middle of the gradient: 3.5:1 and more).
    private static let upcomingRingOpacity = 0.6
    private static let restDashOpacity = 0.6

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
            Spacer(minLength: 8)
            weekDots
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
                .fill(Color.primary)
                .frame(width: 14, height: 14)
        case .today:
            Circle()
                .fill(Color.primary.opacity(0.35))
                .overlay(
                    Circle()
                        .strokeBorder(Color.primary, lineWidth: 2)
                )
                .frame(width: 14, height: 14)
        case .upcoming:
            Circle()
                .strokeBorder(Color.primary.opacity(Self.upcomingRingOpacity), lineWidth: 1.5)
                .frame(width: 14, height: 14)
        case .rest:
            // A dash on its own: inside a ring it looked like an upcoming day.
            Rectangle()
                .fill(Color.primary.opacity(Self.restDashOpacity))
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
