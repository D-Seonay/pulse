import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The small home-screen widget for load (mock-up `ios-page2`): the ACWR ratio large, its zone, the gauge bar and the 0,8 / 1,3
/// bounds under their place on the bar.
public struct LoadWidgetSmallView: View {
    private let content: LoadWidgetContent

    public init(content: LoadWidgetContent) {
        self.content = content
    }

    public var body: some View {
        LoadWidgetSmallViewBody(content: content)
            .dynamicTypeSize(...WidgetTypeCap.loadSmall)
    }
}

/// Le contenu de la vue, plafonné par `LoadWidgetSmallView` : ses `@ScaledMetric` lisent la taille déjà plafonnée.
struct LoadWidgetSmallViewBody: View {
    let content: LoadWidgetContent

    @ScaledMetric(relativeTo: .caption) private var headerSize = 12
    @ScaledMetric(relativeTo: .largeTitle) private var ratioSize = 38
    @ScaledMetric(relativeTo: .caption) private var zoneSize = 12.5
    @ScaledMetric(relativeTo: .caption2) private var boundsSize = 11

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 4)
            bigRatio
            zoneLabel
            Spacer(minLength: 8)
            gaugeBar
            Spacer(minLength: 4)
            boundsRow
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }

    private var header: some View {
        Label {
            Text(LoadWidgetContent.displayName)
        } icon: {
            Image(systemName: "chart.line.uptrend.xyaxis")
        }
        .font(.system(size: headerSize, weight: .bold))
        .foregroundStyle(PulsePalette.muted)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private var bigRatio: some View {
        Text(content.ratioText)
            .font(.system(size: ratioSize, weight: .light).monospacedDigit())
            .foregroundStyle(PulsePalette.text)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var zoneLabel: some View {
        Text(content.zoneText)
            .font(.system(size: zoneSize, weight: .bold))
            .foregroundStyle(content.zone?.tint ?? PulsePalette.muted)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }

    private var gaugeBar: some View {
        GeometryReader { proxy in
            let fraction = LoadGaugeGeometry.fraction(ratio: content.ratio)
            let xPos = min(max(proxy.size.width * fraction, 4), proxy.size.width - 4)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: PulsePalette.run, location: 0),
                                .init(color: PulsePalette.ok, location: 0.2),
                                .init(color: PulsePalette.ok, location: 0.6),
                                .init(color: PulsePalette.warn, location: 0.78),
                                .init(color: PulsePalette.bad, location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 7)
                if content.hasRatio {
                    Circle()
                        .fill(PulsePalette.text)
                        .frame(width: 11, height: 11)
                        .offset(x: xPos - 5.5)
                }
            }
        }
        .frame(height: 11)
    }

    /// 0,8 and 1,3 under the points where they fall on the bar (20 % and 60 % of its width), each with a small tick: written at
    /// the two ends, they made 1,12 look outside the optimal zone.
    private var boundsRow: some View {
        GeometryReader { proxy in
            ForEach(Self.bounds, id: \.self) { bound in
                VStack(spacing: 1) {
                    Rectangle()
                        .fill(PulsePalette.muted)
                        .frame(width: 1, height: 3)
                    Text(verbatim: PulseFormat.decimal(bound, maxFractionDigits: 1))
                        .fixedSize()
                }
                .position(x: proxy.size.width * LoadGaugeGeometry.fraction(ratio: bound), y: proxy.size.height / 2)
            }
        }
        .frame(height: boundsSize + 6)
        .font(.system(size: boundsSize, weight: .semibold))
        .foregroundStyle(PulsePalette.muted)
    }

    /// The bounds of the optimal zone.
    static let bounds: [Double] = [0.8, 1.3]
}

#Preview("Petit Charge Widget") {
    LoadWidgetSmallView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .padding(16)
        .frame(width: 158, height: 158)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}

#Preview("Petit Charge Widget, accessibilité 3") {
    LoadWidgetSmallView(content: .sample(at: Date(), calendar: Calendar(identifier: .gregorian)))
        .dynamicTypeSize(.accessibility3)
        .padding(16)
        .frame(width: 158, height: 158)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(PulsePalette.background)
}
