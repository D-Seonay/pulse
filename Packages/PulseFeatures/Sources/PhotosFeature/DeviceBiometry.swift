import Foundation
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif

/// La biométrie de l'appareil, pour nommer le verrou des photos de corps : Face ID, Touch ID, ou rien (le verrou demande
/// alors le code de l'iPhone).
enum DeviceBiometry: Equatable, Sendable {
    case faceID
    case touchID
    case none

    /// Lue une fois : le matériel ne change pas. `biometryType` n'est renseigné qu'après `canEvaluatePolicy`, quel que soit son
    /// résultat : une biométrie présente mais pas configurée garde son nom. Optic ID n'existe pas sur iPhone, il vaut `none`.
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
