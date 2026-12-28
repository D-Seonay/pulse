import Foundation
import PulseDomain

extension SessionDetailModel {
    /// The eyebrow of a share card other than strength: « Vélo », « Activité », otherwise « Course ».
    nonisolated static func enduranceName(of kind: SessionKind) -> String {
        switch kind {
        case .ride: String(localized: "Vélo", bundle: .module)
        case .activity: String(localized: "Activité", bundle: .module)
        case .strength, .run: String(localized: "Course", bundle: .module)
        }
    }
}
