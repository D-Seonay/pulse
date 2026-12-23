import Foundation
import PulseDomain

/// The current block of a guided intervals run, flat as in `PulseRunAttributes.ContentState`, whose package does not depend on
/// the domain: its kind (`IntervalBlockKind.rawValue`), its rank, the number of efforts, its length in seconds or meters and its
/// planned end. The app writes it into the Live Activity state, the widget reads it back: both go through here.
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

    /// All fields `nil` for a free run or a finished intervals run.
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

    /// The block read back; `nil` for a free run or an unknown kind. When paused, the planned end does not count.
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
