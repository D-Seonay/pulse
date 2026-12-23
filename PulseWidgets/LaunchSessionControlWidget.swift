import AppIntents
import Foundation
import PulseDomain
import SwiftUI
import WidgetKit

/// iOS 18 control widget for Control Center, the Lock Screen and the Action Button:
/// launches today's session directly.
struct LaunchSessionControlWidget: ControlWidget {
    static let kind = "fr.seonay.pulse.LaunchSessionControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: LaunchTodaySessionIntent()) {
                Label("Séance du jour", systemImage: "dumbbell.fill")
            }
        }
        .displayName("Séance du jour")
        .description("Lance la séance du jour dans Pulse, ou rouvre celle en cours.")
    }
}

/// Opens Pulse on the `start-session` link: Today starts today's session, or reopens the one in progress. On a day with no
/// strength session to start, Today stays shown.
struct LaunchTodaySessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Démarrer la séance"
    static let description = IntentDescription("Ouvre Pulse et lance la séance du jour.")
    /// The control's button only: Shortcuts and Spotlight already offer the app's shortcut, which does the same thing.
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult & OpensIntent {
        guard let url = AppLink.startSession.url else { throw URLError(.badURL) }
        return .result(opensIntent: OpenURLIntent(url))
    }
}
