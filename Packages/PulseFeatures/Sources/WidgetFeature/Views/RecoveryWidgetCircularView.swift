import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The circular Lock Screen widget (mock-up `ios-verrouille`): the gauge and the score, with no other text.
/// The Lock Screen renders it in monochrome: the shape of the arc and the digit carry the information.
public struct RecoveryWidgetCircularView: View {
    private let content: RecoveryWidgetContent

    public init(content: RecoveryWidgetContent) {
        self.content = content
    }

    public var body: some View {
        RecoveryGauge(score: content.score.map(Double.init), category: content.category, style: .compact, animatesReveal: false)
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(content.accessibilityLabel)
    }
}

#Preview("Score du jour") {
    RecoveryWidgetCircularView(content: .sample(at: Date(timeIntervalSinceReferenceDate: 0), calendar: Calendar(identifier: .gregorian)))
        .frame(width: 76, height: 76)
        .background(.white.opacity(0.18), in: Circle())
        .foregroundStyle(.white)
        .padding()
        .background(.black)
}

#Preview("Pas encore prêt") {
    RecoveryWidgetCircularView(content: .make(snapshot: nil, at: Date(timeIntervalSinceReferenceDate: 0),
                                              calendar: Calendar(identifier: .gregorian)))
        .frame(width: 76, height: 76)
        .background(.white.opacity(0.18), in: Circle())
        .foregroundStyle(.white)
        .padding()
        .background(.black)
}
