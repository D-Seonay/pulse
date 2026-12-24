import PulseDesignSystem
import PulseDomain
import SwiftUI
import WidgetKit

/// The small home-screen widget for consistency (mock-up `ios-accueil`): flame, number of weeks, the week's dots with their
/// weekday initials, and progress as « 3 sur 5 cette semaine ».
/// Everything follows the environment's `foregroundStyle`, dots included: the extension puts the theme ink on the gradient, and the
/// system foreground in tinted, clear or sleep mode. The number and the dots go in the accent group.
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

/// The content of the view, capped by `StreakWidgetSmallView`: its `@ScaledMetric` values read the already capped size.
struct StreakWidgetSmallViewBody: View {
    let content: StreakWidgetContent

    /// The ring of an upcoming day and the rest dash, in the foreground ink (`.foreground`, never `Color.primary`, which would
    /// ignore the ink set by the extension): 3.5:1 and more from one end of the gradient to the other, in both appearances.
    private static let upcomingRingOpacity = 0.6
    private static let restDashOpacity = 0.6
    /// Today itself: a pale disc under its full ring.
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

#Preview("Small Streak Widget") {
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

// The system foreground, without the gradient: what the extension sets in StandBy, tinted or clear.
#Preview("Small Streak Widget, monochrome without background") {
    StreakWidgetSmallView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .foregroundStyle(.primary)
        .padding(16)
        .frame(width: 158, height: 158)
        .background(.black)
        .environment(\.colorScheme, .dark)
}

#Preview("Small Streak Widget, accessibility 3") {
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
