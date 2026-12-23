import AppIntents
import Foundation
import PulseDomain
import SwiftUI
import WidgetKit

/// iOS 18 control widget for Control Center, the Lock Screen and the Action Button:
/// opens the recovery score and dashboard right away.
struct RecoveryScoreControlWidget: ControlWidget {
    static let kind = "fr.seonay.pulse.RecoveryScoreControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenRecoveryScoreIntent()) {
                Label("Récupération", systemImage: "heart.fill")
            }
        }
        .displayName("Récupération")
        .description("Ouvre immédiatement ton tableau de bord de récupération.")
    }
}

/// Opens Pulse on the `today` link: Today, its score and its recovery card, whatever screen was left open.
struct OpenRecoveryScoreIntent: AppIntent {
    static let title: LocalizedStringResource = "Consulter la récupération"
    static let description = IntentDescription("Ouvre Pulse sur le tableau de bord de récupération.")
    /// The control's button only: Shortcuts and Spotlight already offer the app's shortcut, which does the same thing.
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult & OpensIntent {
        guard let url = AppLink.today.url else { throw URLError(.badURL) }
        return .result(opensIntent: OpenURLIntent(url))
    }
}
