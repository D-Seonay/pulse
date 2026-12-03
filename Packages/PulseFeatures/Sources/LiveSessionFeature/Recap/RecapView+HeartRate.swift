import PulseDesignSystem
import SwiftUI

extension RecapView {
    /// La FC de la montre, sous les tuiles : une ligne, lue en entier par VoiceOver.
    func heartRateLine(_ text: String, spoken: String?) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "heart.fill").accessibilityHidden(true)
        }
        .font(.footnote)
        .foregroundStyle(PulsePalette.text2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? text)
    }
}
