import Foundation
import PulseDomain
import Synchronization

/// Le bilan d'un bloc fini (#247), sur la carte de fin de bloc de l'accueil : les séances faites pendant ses semaines et les
/// records battus.
public struct BlockReview: Sendable, Equatable {
    public var programID: UUID
    public var block: TrainingBlock
    /// Les séances du programme terminées pendant le bloc.
    public var sessionsDone: Int
    /// Les séries marquées record dans les séances terminées pendant le bloc, tous programmes confondus.
    public var records: Int

    public init(programID: UUID, block: TrainingBlock, sessionsDone: Int, records: Int) {
        self.programID = programID
        self.block = block
        self.sessionsDone = sessionsDone
        self.records = records
    }

    /// La clé qui retient « Plus tard » pour ce bloc-là : un bloc relancé a une autre clé, sa propre carte.
    public var dismissalKey: String { BlockReviewer.dismissalKey(programID: programID, block: block) }
}

/// Le bilan à proposer, une fois les semaines du bloc passées.
public enum BlockReviewer {
    /// La carte reste proposée trois semaines après la fin du bloc ; ensuite, l'éditeur de programme suffit pour en relancer un.
    public static let offerDays = 21

    /// La fenêtre des séances à lire pour le bilan : du premier lundi au lundi qui suit la dernière semaine ; `nil` quand le
    /// programme n'a pas de bloc fini depuis moins de trois semaines.
    public static func window(program: Program?, now: Date, calendar: Calendar) -> DateInterval? {
        guard let block = program?.block, case .finished(let end)? = block.position(on: now, calendar: calendar),
              let start = block.start(calendar: calendar),
              let lastOffer = calendar.date(byAdding: .day, value: offerDays, to: end), now < lastOffer else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// Le bilan du bloc fini de `program` à partir des séances de sa fenêtre (`window`) ; `nil` hors de la fenêtre d'offre.
    public static func review(program: Program?, sessions: [WorkoutSession], now: Date, calendar: Calendar) -> BlockReview? {
        guard let program, let block = program.block, let window = window(program: program, now: now, calendar: calendar) else {
            return nil
        }
        let done = sessions.filter { $0.status == .completed && window.start <= $0.startedAt && $0.startedAt < window.end }
        return BlockReview(programID: program.id, block: block,
                           sessionsDone: done.filter { $0.programID == program.id }.count,
                           records: done.reduce(0) { $0 + $1.sets.filter(\.isPersonalRecord).count })
    }

    static func dismissalKey(programID: UUID, block: TrainingBlock) -> String {
        "\(programID.uuidString)|\(block.startDayKey)|\(block.weeks)"
    }
}

/// Retient les bilans de bloc écartés (« Plus tard ») sur l'accueil.
public protocol BlockReviewDismissals: Sendable {
    func isDismissed(_ key: String) -> Bool
    func dismiss(_ key: String)
}

/// Refus gardé dans `UserDefaults`. Une seule clé suffit : seul le dernier bloc fini du programme actif est proposé.
public final class UserDefaultsBlockReviewDismissals: BlockReviewDismissals {
    private let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    static let key = "pulse.blockReview.dismissed"

    public func isDismissed(_ key: String) -> Bool {
        defaults.string(forKey: Self.key) == key
    }

    public func dismiss(_ key: String) {
        defaults.set(key, forKey: Self.key)
    }
}

/// Refus en mémoire, pour les tests et les aperçus.
public final class InMemoryBlockReviewDismissals: BlockReviewDismissals {
    private let dismissed = Mutex<String?>(nil)

    public init() {}

    public func isDismissed(_ key: String) -> Bool {
        dismissed.withLock { $0 == key }
    }

    public func dismiss(_ key: String) {
        dismissed.withLock { $0 = key }
    }
}
