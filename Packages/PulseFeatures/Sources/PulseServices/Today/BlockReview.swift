import Foundation
import PulseDomain
import Synchronization

/// The recap of a finished block (#247), on the Today tab end-of-block card: the sessions done during its weeks and the
/// records beaten.
public struct BlockReview: Sendable, Equatable {
    public var programID: UUID
    public var block: TrainingBlock
    /// The program's sessions completed during the block.
    public var sessionsDone: Int
    /// The sets marked as records in the sessions completed during the block, all programs combined.
    public var records: Int

    public init(programID: UUID, block: TrainingBlock, sessionsDone: Int, records: Int) {
        self.programID = programID
        self.block = block
        self.sessionsDone = sessionsDone
        self.records = records
    }

    /// The key that remembers « Plus tard » for this block: a restarted block has another key, its own card.
    public var dismissalKey: String { BlockReviewer.dismissalKey(programID: programID, block: block) }
}

/// The recap to offer, once the block's weeks have passed.
public enum BlockReviewer {
    /// The card stays offered for three weeks after the block ends; after that, the program editor is enough to start a new one.
    public static let offerDays = 21

    /// The window of sessions to read for the recap: from the first Monday to the Monday after the last week; `nil` when the
    /// program has no block finished less than three weeks ago.
    public static func window(program: Program?, now: Date, calendar: Calendar) -> DateInterval? {
        guard let block = program?.block, case .finished(let end)? = block.position(on: now, calendar: calendar),
              let start = block.start(calendar: calendar),
              let lastOffer = calendar.date(byAdding: .day, value: offerDays, to: end), now < lastOffer else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// The recap of the finished block of `program` from the sessions of its window (`window`); `nil` outside the offer window.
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

/// Remembers the block recaps dismissed (« Plus tard ») on the Today tab.
public protocol BlockReviewDismissals: Sendable {
    func isDismissed(_ key: String) -> Bool
    func dismiss(_ key: String)
}

/// Dismissal kept in `UserDefaults`. One key is enough: only the last finished block of the active program is offered.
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

/// In-memory dismissal, for tests and previews.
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
