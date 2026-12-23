import Foundation
import LocalAuthentication
import PulseDomain

/// Face ID, Touch ID or the iPhone passcode, to unlock the body photos. A new context on every call: a successful
/// authentication never opens a second one.
struct LocalAuthenticationOwnerAuthenticator: DeviceOwnerAuthenticating {
    /// False only when the iPhone has no passcode. Any other failure (biometrics locked or not set up) leaves the lock in
    /// place: the request then falls back to the passcode, and the section never opens without it.
    func isAvailable() async -> Bool {
        var error: NSError?
        guard !LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        return !Self.isPasscodeNotSet(error)
    }

    /// A cancellation or a failure counts as a refusal.
    func authenticate(reason: String) async -> Bool {
        do {
            return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }

    static func isPasscodeNotSet(_ error: NSError?) -> Bool {
        guard let error, error.domain == LAErrorDomain else { return false }
        return error.code == LAError.Code.passcodeNotSet.rawValue
    }
}
