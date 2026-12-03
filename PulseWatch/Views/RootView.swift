import PulseWatchLink
import SwiftUI

/// L'écran de la montre, choisi par le modèle (spec V2c §4.2 à §4.5), sur fond noir pur. La perte du lien pendant une séance est
/// annoncée à VoiceOver (« iPhone injoignable ») en plus de la ligne affichée.
struct RootView: View {
    let model: WatchSessionModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            screen
        }
        .onChange(of: model.isReachable) { wasReachable, isReachable in
            guard wasReachable, !isReachable, model.state != nil else { return }
            AccessibilityNotification.Announcement(WatchSessionText.unreachable).post()
        }
    }

    @ViewBuilder private var screen: some View {
        switch model.screen {
        case .idle: IdleView(model: model)
        case .healthPermission: HealthPermissionView(model: model)
        case .set: SetView(model: model)
        case .rest: RestView(model: model)
        case .allDone: AllDoneView(model: model)
        case .ended: EndedView()
        case .waitingOnPhone: WaitingOnPhoneView()
        }
    }
}

#Preview("Série") {
    WatchPreview(.set) { RootView(model: $0) }
}

#Preview("Repos, texte le plus grand") {
    WatchPreview(.rest) { RootView(model: $0) }
        .dynamicTypeSize(.accessibility5)
}
