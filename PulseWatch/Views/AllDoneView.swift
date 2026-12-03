import PulseWatchLink
import SwiftUI

/// Dernière série validée (spec V2c §4.3, Q3) : « Toutes les séries sont faites », « Termine la séance sur l'iPhone ». La montre
/// ne termine jamais la séance ; la FC et la durée restent affichées.
struct AllDoneView: View {
    let model: WatchSessionModel

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.circle")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    Text(WatchSessionText.allSetsDone)
                        .font(.headline)
                    Text(WatchSessionText.finishOnPhone)
                        .font(.footnote)
                        .foregroundStyle(WatchStyle.secondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(WatchAccessibilityID.allDone)
                if !isLuminanceReduced {
                    SessionStatusView(model: model)
                }
                SessionFooter(heartRate: model.heartRate, startedAt: isLuminanceReduced ? nil : model.state?.startedAt)
            }
        }
    }
}

#if DEBUG
#Preview("Toutes les séries") {
    WatchPreview(.allDone) { AllDoneView(model: $0) }
}

#Preview("Toutes les séries, texte le plus grand") {
    WatchPreview(.allDone) { AllDoneView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}
#endif
