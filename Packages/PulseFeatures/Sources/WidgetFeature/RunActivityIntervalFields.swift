import Foundation
import PulseDomain

/// Le bloc en cours d'un fractionné guidé, à plat comme dans `PulseRunAttributes.ContentState`, dont le paquet ne dépend pas du
/// domaine : sa nature (`IntervalBlockKind.rawValue`), son rang, le nombre d'efforts, sa longueur en secondes ou en mètres et sa
/// fin prévue. L'app l'écrit dans l'état de la Live Activity, le widget le relit : les deux passent par ici.
public struct RunActivityIntervalFields: Sendable, Equatable {
    public var kind: String?
    public var repetition: Int?
    public var repetitions: Int?
    public var seconds: Int?
    public var meters: Int?
    public var endsAt: Date?

    public init(kind: String?, repetition: Int?, repetitions: Int?, seconds: Int?, meters: Int?, endsAt: Date?) {
        self.kind = kind
        self.repetition = repetition
        self.repetitions = repetitions
        self.seconds = seconds
        self.meters = meters
        self.endsAt = endsAt
    }

    /// Tous les champs à `nil` pour une course libre ou un fractionné terminé.
    public init(_ interval: RunActivityInterval?) {
        var seconds: Int?
        var meters: Int?
        switch interval?.block.length {
        case .seconds(let value)?: seconds = value
        case .meters(let value)?: meters = value
        case nil: break
        }
        self.init(kind: interval?.block.kind.rawValue, repetition: interval?.block.repetition, repetitions: interval?.repetitions,
                  seconds: seconds, meters: meters, endsAt: interval?.endsAt)
    }

    /// Le bloc relu ; `nil` pour une course libre ou une nature inconnue. En pause, la fin prévue ne compte pas.
    public func interval(isPaused: Bool) -> RunActivityInterval? {
        guard let kind = kind.flatMap(IntervalBlockKind.init(rawValue:)), let repetitions else { return nil }
        let length: IntervalLength
        if let seconds {
            length = .seconds(seconds)
        } else if let meters {
            length = .meters(meters)
        } else {
            return nil
        }
        return RunActivityInterval(block: IntervalBlock(kind: kind, repetition: repetition ?? 0, length: length),
                                   repetitions: repetitions, endsAt: isPaused ? nil : endsAt)
    }
}
