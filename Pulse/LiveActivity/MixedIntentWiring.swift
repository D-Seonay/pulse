import Foundation
import PulseLiveActivity
import PulseServices

/// Plugs the « Étape suivante », Pause and Resume buttons of the mixed-day Live Activity into the app's only mixed-session
/// service, before any scene: a button can wake the app in the background. The tabs' coordinator follows the service's state
/// stream, so the resume bar and the open screen move on their own; a finish from the activity ends that stream, and the
/// coordinator opens the recap.
enum MixedIntentWiring {
    /// At launch, before an intent runs. The handler waits for the service, the save of a finish included: the intent keeps the
    /// process alive until then. Without a session in progress, the button of a stale activity changes nothing.
    @MainActor
    static func install(service: MixedSessionService) {
        MixedIntentBridge.handler = { control in
            await service.handle(control.serviceControl)
        }
    }
}

extension MixedActivityControl {
    /// The service's gesture for this Live Activity button.
    var serviceControl: MixedControl {
        switch self {
        case .advance: .advance
        case .pause: .pause
        case .resume: .resume
        }
    }
}
