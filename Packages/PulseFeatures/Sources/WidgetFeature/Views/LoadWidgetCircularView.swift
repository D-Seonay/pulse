import PulseDesignSystem
import SwiftUI

/// La vue circulaire de l'écran verrouillé pour le widget Charge (ACWR) : le cadran gradué de la récupération
/// (`LoadGaugeDial`), le ratio au centre. L'écran verrouillé le rend en monochrome : la forme des graduations et le chiffre portent
/// l'information.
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

/// Le contenu de la vue, plafonné par `LoadWidgetCircularView` : ses `@ScaledMetric` lisent la taille déjà plafonnée.
struct LoadWidgetCircularViewBody: View {
    let content: LoadWidgetContent

    @ScaledMetric(relativeTo: .footnote) private var ratioSize = 14

    var body: some View {
        ZStack {
            // Sans ratio, les graduations restent éteintes au lieu d'allumer un arc pour une valeur qui n'existe pas.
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
