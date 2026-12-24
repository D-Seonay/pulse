import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The small Home Screen widget (mock-up `ios-accueil`): « Récupération »,
/// the compact gauge, the category in bold, the session.
/// Colors follow the environment's `foregroundStyle`: the extension puts the ink on the opal background,
/// and lets the system tint in monochrome (Sleep Focus at night); legibility relies on luminance only,
/// never on color alone.
public struct RecoveryWidgetSmallView: View {
    private let content: RecoveryWidgetContent

    public init(content: RecoveryWidgetContent) {
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(RecoveryWidgetContent.displayName)
            } icon: {
                Image(systemName: "heart.fill")
            }
            .font(.system(.caption2, weight: .semibold))
            // The hierarchical gray `.secondary` falls under 4.5:1 on opal; ink at 70% stays above it, like `opalMuted` (58%).
            .opacity(0.7)
            .lineLimit(1)
            RecoveryGauge(score: content.score.map(Double.init), category: content.category, style: .compact, animatesReveal: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 1) {
                Text(content.categoryText)
                    .font(.system(.footnote, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let footer = content.footer {
                    Text(footer)
                        .font(.system(.caption2))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // A 158 pt widget has no room for accessibility sizes: the VoiceOver label carries all the text.
        .dynamicTypeSize(...WidgetTypeCap.recoverySmall)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }
}

#Preview("Séance allégée, sur opale") {
    RecoveryWidgetSmallView(content: .sample(at: Date(timeIntervalSinceReferenceDate: 0), calendar: Calendar(identifier: .gregorian)))
        .foregroundStyle(PulsePalette.opalInk)
        .padding(16)
        .frame(width: 158, height: 158)
        .background(PulsePalette.opal, in: RoundedRectangle(cornerRadius: 22))
        .padding()
}

#Preview("Pas encore prêt, monochrome sombre") {
    RecoveryWidgetSmallView(content: .make(snapshot: nil, at: Date(timeIntervalSinceReferenceDate: 0),
                                           calendar: Calendar(identifier: .gregorian)))
        .padding(16)
        .frame(width: 158, height: 158)
        .background(.black, in: RoundedRectangle(cornerRadius: 22))
        .foregroundStyle(.white)
        .padding()
}

#Preview("Séance allégée, sur opale, accessibilité 3") {
    RecoveryWidgetSmallView(content: .sample(at: Date(timeIntervalSinceReferenceDate: 0), calendar: Calendar(identifier: .gregorian)))
        .dynamicTypeSize(.accessibility3)
        .foregroundStyle(PulsePalette.opalInk)
        .padding(16)
        .frame(width: 158, height: 158)
        .background(PulsePalette.opal, in: RoundedRectangle(cornerRadius: 22))
        .padding()
}
