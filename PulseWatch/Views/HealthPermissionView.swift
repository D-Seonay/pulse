import PulseWatchLink
import SwiftUI

/// Avant la demande système d'autorisation Santé (spec V2c §4.1) : une phrase qui explique l'usage, puis « Continuer », qui ouvre
/// la demande. Refusée, la séance continue sur la montre sans FC, et l'écran de série le dit en une ligne.
struct HealthPermissionView: View {
    let model: WatchSessionModel

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: "heart.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text(WatchSessionText.healthExplanation)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                Button {
                    Task { await model.requestHealthAuthorization() }
                } label: {
                    Text(WatchSessionText.healthContinue)
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(WatchAccessibilityID.healthPermission)
        }
    }
}

#if DEBUG
#Preview("Santé") {
    WatchPreview(.healthPermission) { HealthPermissionView(model: $0) }
}

#Preview("Santé, texte le plus grand") {
    WatchPreview(.healthPermission) { HealthPermissionView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}
#endif
