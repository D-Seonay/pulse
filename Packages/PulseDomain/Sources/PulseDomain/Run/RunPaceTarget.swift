import Foundation

/// A reference effort for the target pace: a distance run in a time, on the day of the run. Kept with the target to say where it
/// comes from (« d'après ton 5 km en 24:30 du 12 nov. »).
public struct RunPaceEffort: Sendable, Equatable, Codable {
    /// The reference distance of the paces (m).
    public static let fiveKMeters = 5_000.0
    /// The exponent of the Riegel formula.
    public static let riegelExponent = 1.06
    /// Older efforts no longer tell the current fitness (days).
    public static let windowDays = 180
    /// Below this distance, the Riegel formula extrapolates too far: the effort is not kept (m).
    public static let minimumMeters = 3_000.0
    /// An equivalent 5 km under 12 min 30 is a measurement error (the world record is 12 min 35); beyond an hour, it is walking,
    /// which says nothing about running pace (s).
    public static let plausibleFiveKSeconds: ClosedRange<Double> = 750...3_600

    public var meters: Double
    public var seconds: Double
    /// The start of the run.
    public var date: Date

    public init(meters: Double, seconds: Double, date: Date) {
        self.meters = meters
        self.seconds = seconds
        self.date = date
    }

    /// The equivalent time over 5 km, by the Riegel formula: T2 = T1 × (D2 / D1)^1.06 (s).
    public var fiveKSeconds: Double {
        guard meters > 0 else { return .infinity }
        return seconds * pow(Self.fiveKMeters / meters, Self.riegelExponent)
    }

    /// The pace of the equivalent 5 km (s/km).
    public var fiveKPace: Double {
        fiveKSeconds / (Self.fiveKMeters / 1_000)
    }

    /// True if the effort can serve as a reference: long enough, and a plausible equivalent 5 km.
    public var isUsable: Bool {
        meters >= Self.minimumMeters && seconds > 0 && Self.plausibleFiveKSeconds.contains(fiveKSeconds)
    }

    /// The best usable effort of the last `windowDays` days: the fastest once brought back to 5 km; on a tie, the most recent.
    /// `nil` without a usable effort.
    public static func best(of efforts: [RunPaceEffort], now: Date, calendar: Calendar) -> RunPaceEffort? {
        let start = calendar.date(byAdding: .day, value: -windowDays, to: now) ?? .distantPast
        return efforts
            .filter { $0.isUsable && $0.date >= start && $0.date <= now }
            .min { $0.fiveKSeconds != $1.fiveKSeconds ? $0.fiveKSeconds < $1.fiveKSeconds : $0.date > $1.date }
    }
}

/// A pace range, in seconds per kilometer: `fastest` is the fastest bound (the smallest number).
public struct RunPaceRange: Sendable, Equatable, Codable {
    public var fastest: Int
    public var slowest: Int

    public init(fastest: Int, slowest: Int) {
        self.fastest = fastest
        self.slowest = slowest
    }

    /// True if the pace is faster than the fast bound.
    public func isFaster(_ pace: Int) -> Bool { pace < fastest }

    /// True if the pace is slower than the slow bound.
    public func isSlower(_ pace: Int) -> Bool { pace > slowest }
}

/// The target pace of a planned run, taken from a recent effort brought back to 5 km:
/// - easy or long run: 5 km pace + 60 to + 90 s/km, and 10 s/km more under moderate fatigue;
/// - efforts of a guided intervals run: 5 km pace (± 5 s/km) for a short effort (≤ 1 200 m or ≤ 5 min), 10 km pace
///   (5 km × 1.04, ± 5 s/km) beyond.
/// No heart rate: the user may not have a watch.
public struct RunPaceTarget: Sendable, Equatable, Codable {
    /// A pace held for the whole run, or the pace of the efforts of an intervals run.
    public enum Kind: String, Sendable, Codable {
        case steady
        case effort
    }

    /// The gap of the easy run from the 5 km pace (s/km).
    public static let easyOffset = 60...90
    /// The shift of the easy range under moderate fatigue (s/km).
    public static let fatigueShift = 10
    /// The tolerance around the pace of an effort (s/km).
    public static let effortTolerance = 5
    /// The 10 km pace from the 5 km pace.
    public static let tenKFactor = 1.04
    /// An effort up to this distance (m) or this duration (s) is run at the 5 km pace.
    public static let shortEffortMeters = 1_200
    public static let shortEffortSeconds = 300

    public var kind: Kind
    public var range: RunPaceRange
    /// The effort the target comes from.
    public var source: RunPaceEffort
    /// True when the easy range was shifted by `fatigueShift` for moderate fatigue.
    public var isEased: Bool

    public init(kind: Kind, range: RunPaceRange, source: RunPaceEffort, isEased: Bool = false) {
        self.kind = kind
        self.range = range
        self.source = source
        self.isEased = isEased
    }

    /// The target of a run of type `runType` (and of its guided intervals), from `source`. `eased`: moderate fatigue, the easy
    /// range shifts by 10 s/km (the efforts of an intervals run, already lightened in reps, do not change). `nil` without a usable
    /// effort, without a type, or for unguided intervals (nothing says the length of their efforts).
    public static func make(runType: RunType?, intervals: IntervalWorkout?, source: RunPaceEffort?,
                            eased: Bool) -> RunPaceTarget? {
        guard let source, source.isUsable, let runType else { return nil }
        let fiveK = source.fiveKPace
        switch runType {
        case .easy, .long:
            // The base is rounded to 5 s: « 5:55–6:25 » reads better than « 5:54–6:24 ».
            let base = Int((fiveK / 5).rounded()) * 5 + (eased ? fatigueShift : 0)
            return RunPaceTarget(kind: .steady,
                                 range: RunPaceRange(fastest: base + easyOffset.lowerBound, slowest: base + easyOffset.upperBound),
                                 source: source, isEased: eased)
        case .intervals:
            guard let intervals else { return nil }
            let pace = Int((isShort(intervals.clamped.effort) ? fiveK : fiveK * tenKFactor).rounded())
            return RunPaceTarget(kind: .effort,
                                 range: RunPaceRange(fastest: pace - effortTolerance, slowest: pace + effortTolerance),
                                 source: source)
        }
    }

    /// True for a short effort: up to 1 200 m, or up to 5 min.
    public static func isShort(_ effort: IntervalLength) -> Bool {
        switch effort {
        case .meters(let meters): meters <= shortEffortMeters
        case .seconds(let seconds): seconds <= shortEffortSeconds
        }
    }
}
