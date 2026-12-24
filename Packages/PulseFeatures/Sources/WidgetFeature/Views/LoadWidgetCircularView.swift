import PulseDesignSystem
import SwiftUI

/// The circular Lock Screen view for the Load widget (ACWR): the graduated recovery dial
/// (`LoadGaugeDial`), the ratio in the center. The Lock Screen renders it in monochrome: the shape of the ticks and the digit
/// carry the information.
public struct LoadWidgetCircularView: View {
    private let content: LoadWidgetContent

    public init(content: LoadWidgetContent) {
        self.content = content
    }

    public var body: some View {
        LoadWidgetCircularViewBody(content: content)
            .dynamicTypeSize(...WidgetTypeCap.loadCircular)
    }
}

/// The content of the view, capped by `LoadWidgetCircularView`: its `@ScaledMetric` values read the already capped size.
struct LoadWidgetCircularViewBody: View {
    let content: LoadWidgetContent

    @ScaledMetric(relativeTo: .footnote) private var ratioSize = 14

    var body: some View {
        ZStack {
            // With no ratio, the ticks stay off instead of lighting an arc for a value that does not exist.
            LoadGaugeDial(ratio: content.hasRatio ? content.ratio : nil)
            Text(content.ratioText)
                .font(.system(size: ratioSize, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 10)
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }
}

#Preview("Circulaire Charge") {
    LoadWidgetCircularView(content: .sample(at: .now, calendar: .current))
        .frame(width: 76, height: 76)
        .background(.white.opacity(0.18), in: Circle())
        .foregroundStyle(.white)
        .padding()
        .background(.black)
}

#Preview("Circulaire Charge, accessibilité 3") {
    LoadWidgetCircularView(content: .sample(at: .now, calendar: .current))
        .dynamicTypeSize(.accessibility3)
        .frame(width: 76, height: 76)
        .background(.white.opacity(0.18), in: Circle())
        .foregroundStyle(.white)
        .padding()
        .background(.black)
}
