import PulseWatchLink
import SwiftUI

/// Les annonces VoiceOver de la montre (« Repos terminé » et la série suivante) : priorité normale, elles attendent la parole en
/// cours sans la couper. Sans VoiceOver, rien n'est dit.
struct VoiceOverAnnouncer: WatchAnnouncing {
    func announce(_ text: String) async {
        await MainActor.run { AccessibilityNotification.Announcement(text).post() }
    }
}
