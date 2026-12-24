import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The rectangular Lock Screen widget for today's session (mock-up `ios-verrouille`):
/// icon and session title, sets and adjustment, target intensity.
public struct TodaySessionWidgetRectangularView: View {
    private let content: TodaySessionWidgetContent

    public init(content: TodaySessionWidgetContent) {
        self.content = content
    }

    public var body: some View {
        TodaySessionWidgetRectangularViewBody(content: content)
            .dynamicTypeSize(...WidgetTypeCap.sessionRectangular)
    }
}

/// The content of the view, capped by `TodaySessionWidgetRectangularView`: its `@ScaledMetric` values read the already capped size.
struct TodaySessionWidgetRectangularViewBody: View {
    let content: TodaySessionWidgetContent

    @ScaledMetric(relativeTo: .caption) private var detailSize = 12
    @ScaledMetric(relativeTo: .footnote) private var titleSize = 13
    @ScaledMetric(relativeTo: .caption) private var iconSize = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            titleRow
            Text(content.accessorySubtitle)
                .font(.system(size: detailSize))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(content.accessoryDetail)
                .font(.system(size: detailSize))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }

    private var titleRow: some View {
        HStack(spacing: 5) {
            Image(systemName: iconName)
                .font(.system(size: iconSize))
            Text(content.accessoryTitle)
                .font(.system(size: titleSize, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    /// With no session loaded, a reload arrow rather than a dumbbell or a bed.
    private var iconName: String {
        guard content.isReady else { return "arrow.clockwise" }
        return content.isRest ? "bed.double.fill" : "dumbbell.fill"
    }
}

#Preview("Séance Rectangulaire") {
    TodaySessionWidgetRectangularView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .frame(width: 164, height: 66)
        .padding(8)
        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
        .foregroundStyle(.white)
        .padding()
        .background(.black)
}

#Preview("Séance Rectangulaire, accessibilité 3") {
    TodaySessionWidgetRectangularView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .dynamicTypeSize(.accessibility3)
        .frame(width: 164, height: 66)
        .padding(8)
        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
        .foregroundStyle(.white)
        .padding()
        .background(.black)
}
