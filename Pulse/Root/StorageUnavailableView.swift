import PulseDesignSystem
import SwiftUI

/// When the storage could not be opened or read: the app says so, instead of showing onboarding on an empty store,
/// which would suggest that everything is lost. « Réessayer » only exists if reading again may be enough; otherwise
/// only a relaunch of the app reopens the storage. When a newer build wrote the store, only reinstalling that build does.
struct StorageUnavailableView: View {
    static let contactEmail = "contact@seonay.com"

    let canRetry: Bool
    /// A newer build wrote the store: the advice is to reinstall it.
    let fromNewerBuild: Bool
    let retry: () async -> Void
    @State private var isRetrying = false

    var body: some View {
        ZStack {
            PulsePalette.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(PulsePalette.text2)
                        .accessibilityHidden(true)
                    Text(String(localized: "Pulse n'arrive pas à ouvrir tes données"))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(String(localized: """
                    Pulse n'a rien effacé. Tes séances, ton programme et tes réglages ne s'affichent pas tant que le stockage \
                    ne répond pas, pour que rien ne soit écrasé.
                    """))
                    Text(Self.advice(canRetry: canRetry, fromNewerBuild: fromNewerBuild))
                    actions
                }
                .font(.body)
                .foregroundStyle(PulsePalette.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        VStack(spacing: 12) {
            if canRetry {
                Button(String(localized: "Réessayer")) {
                    guard !isRetrying else { return }
                    isRetrying = true
                    Task {
                        await retry()
                        isRetrying = false
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isRetrying)
            }
            if let url = Self.contactURL {
                Link(String(localized: "Écrire à \(Self.contactEmail)"), destination: url)
                    .buttonStyle(LinkButtonStyle())
            }
        }
        .padding(.top, 4)
    }

    /// What is left to do: reinstall the newer build that wrote the store, read again when possible, otherwise relaunch
    /// the app.
    static func advice(canRetry: Bool, fromNewerBuild: Bool) -> String {
        if fromNewerBuild {
            String(localized: """
            Tes données ont été enregistrées par une version de Pulse plus récente, que celle-ci ne sait pas lire. Réinstalle \
            cette version (dans TestFlight : « Builds précédents ») et tout reviendra. Ne supprime pas l'app.
            """)
        } else if canRetry {
            String(localized: """
            Réessaie. Si l'écran revient, ferme complètement Pulse puis rouvre-la, libère de l'espace sur l'iPhone ou \
            redémarre-le.
            """)
        } else {
            String(localized: """
            Ferme complètement Pulse puis rouvre-la. Si l'écran revient, libère de l'espace sur l'iPhone ou redémarre-le.
            """)
        }
    }

    static var contactURL: URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = contactEmail
        components.queryItems = [URLQueryItem(name: "subject", value: String(localized: "Pulse : stockage indisponible"))]
        return components.url
    }
}

#if DEBUG
#Preview("Storage unavailable") {
    StorageUnavailableView(canRetry: false, fromNewerBuild: false) {}
}

#Preview("Storage unavailable, written by a newer build") {
    StorageUnavailableView(canRetry: false, fromNewerBuild: true) {}
}

#Preview("Storage unavailable, read to redo, accessibility 3") {
    StorageUnavailableView(canRetry: true, fromNewerBuild: false) {}
        .dynamicTypeSize(.accessibility3)
}
#endif
