import Foundation
import Synchronization

/// Retient les jours manqués dont l'utilisateur a refusé le rattrapage proposé sur l'accueil.
public protocol CatchUpDismissals: Sendable {
    func isDismissed(_ missedDate: Date) -> Bool
    func dismiss(_ missedDate: Date)
}

/// Refus gardé dans `UserDefaults`. Seul le nom de la suite est retenu : `UserDefaults` n'est pas `Sendable`.
/// Une seule clé suffit : le jour manqué proposé est celui d'hier, il change chaque jour, et un refus plus ancien ne compte plus.
public final class UserDefaultsCatchUpDismissals: CatchUpDismissals {
    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    static let key = "pulse.catchUp.dismissedMissedDay"

    public func isDismissed(_ missedDate: Date) -> Bool {
        defaults.object(forKey: Self.key) as? Double == missedDate.timeIntervalSince1970
    }

    public func dismiss(_ missedDate: Date) {
        defaults.set(missedDate.timeIntervalSince1970, forKey: Self.key)
    }
}

/// Refus en mémoire, pour les tests et les aperçus.
public final class InMemoryCatchUpDismissals: CatchUpDismissals {
    private let dismissed = Mutex<Date?>(nil)

    public init() {}

    public func isDismissed(_ missedDate: Date) -> Bool {
        dismissed.withLock { $0 == missedDate }
    }

    public func dismiss(_ missedDate: Date) {
        dismissed.withLock { $0 = missedDate }
    }
}
