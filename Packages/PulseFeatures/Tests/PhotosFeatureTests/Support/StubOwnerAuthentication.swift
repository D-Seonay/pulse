import Foundation
import PulseDomain
import Synchronization

/// The iPhone passcode, simulated: `available` (the iPhone has a passcode) and `succeeds` (Face ID works) are set during
/// the test, and each authentication request keeps its reason.
final class StubOwnerAuthentication: DeviceOwnerAuthenticating {
    private struct State {
        var available: Bool
        var succeeds: Bool
        var reasons: [String] = []
    }

    private let state: Mutex<State>

    init(available: Bool = true, succeeds: Bool = true) {
        state = Mutex(State(available: available, succeeds: succeeds))
    }

    var available: Bool {
        get { state.withLock { $0.available } }
        set { state.withLock { $0.available = newValue } }
    }

    var succeeds: Bool {
        get { state.withLock { $0.succeeds } }
        set { state.withLock { $0.succeeds = newValue } }
    }

    /// The reasons of the requests, in order.
    var reasons: [String] {
        state.withLock { $0.reasons }
    }

    func isAvailable() async -> Bool {
        available
    }

    func authenticate(reason: String) async -> Bool {
        state.withLock { state in
            state.reasons.append(reason)
            return state.succeeds
        }
    }
}
