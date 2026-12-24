import Foundation
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif

/// The device biometry, to name the body photo lock: Face ID, Touch ID, or nothing (the lock then asks for the iPhone passcode).
enum DeviceBiometry: Equatable, Sendable {
    case faceID
    case touchID
    case none

    /// Read once: the hardware does not change. `biometryType` is only set after `canEvaluatePolicy`, whatever its result: a biometry
    /// that is present but not set up keeps its name. Optic ID does not exist on iPhone, it maps to `none`.
    static let current: DeviceBiometry = {
        #if canImport(LocalAuthentication)
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        default: return .none
        }
        #else
        return .none
        #endif
    }()
}
