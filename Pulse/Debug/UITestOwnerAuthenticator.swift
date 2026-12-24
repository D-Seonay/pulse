#if DEBUG
import Foundation
import PulseDomain
import PulseServices

/// The Face ID fake for UI tests: it answers according to `-PulseOwnerAuthentication`, and never shows the system prompt. It exists
/// only in Debug, and the wiring only plugs it in for the UI test modes (`Wiring.useMemoryDoubles`): the real app, and any Release
/// build, keep the real Face ID.
struct UITestOwnerAuthenticator: DeviceOwnerAuthenticating {
    let scenario: OwnerAuthenticationScenario

    func isAvailable() async -> Bool {
        scenario != .noPasscode
    }

    func authenticate(reason: String) async -> Bool {
        scenario == .succeeds
    }
}
#endif
