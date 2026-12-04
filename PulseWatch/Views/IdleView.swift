import PulseWatchLink
import SwiftUI

/// « Aucune séance en cours », « Démarre ta séance sur l'iPhone » (spec V2c §4.2). Une version trop ancienne d'un des deux
/// appareils s'affiche ici aussi (« Mets Pulse à jour sur tes deux appareils »).
struct IdleView: View {
    let model: WatchSessionModel

    var body: some View {
        MessageView(
            title: WatchSessionText.noSession, detail: WatchSessionText.startOnPhone, note: model.lastError,
            identifier: WatchAccessibilityID.idle
        )
    }
}

/// « Séance terminée », quelques secondes avant l'écran d'attente (§4.3).
struct EndedView: View {
    var body: some View {
        MessageView(
            title: WatchSessionText.sessionEnded, detail: nil, note: nil, systemImage: "checkmark.circle",
            identifier: WatchAccessibilityID.ended
        )
    }
}

/// Séance oubliée (§4.5) : « Séance en attente sur l'iPhone », jusqu'au prochain état.
struct WaitingOnPhoneView: View {
    var body: some View {
        MessageView(
            title: WatchSessionText.sessionWaitingOnPhone, detail: nil, note: nil, systemImage: "iphone",
            identifier: WatchAccessibilityID.waitingOnPhone
        )
    }
}

/// Un message centré, lu d'un seul tenant par VoiceOver. Défilable : au plus grand texte, il dépasse l'écran.
struct MessageView: View {
    let title: String
    let detail: String?
    let note: String?
    var systemImage: String?
    let identifier: String

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.headline)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(WatchStyle.secondary)
                }
                if let note {
                    Label(note, systemImage: "exclamationmark.triangle")
                        .font(.footnote.weight(.semibold))
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
        }
    }
}

#if DEBUG
#Preview("Attente") {
    WatchPreview(.idle) { IdleView(model: $0) }
}

#Preview("Attente, texte le plus grand") {
    WatchPreview(.idle) { IdleView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}

#Preview("Séance terminée") {
    WatchPreview(.ended) { RootView(model: $0) }
}

#Preview("Séance terminée, texte le plus grand") {
    WatchPreview(.ended) { RootView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}

#Preview("En attente sur l'iPhone") {
    WatchPreview(.waitingOnPhone) { RootView(model: $0) }
}

#Preview("En attente sur l'iPhone, texte le plus grand") {
    WatchPreview(.waitingOnPhone) { RootView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}
#endif
