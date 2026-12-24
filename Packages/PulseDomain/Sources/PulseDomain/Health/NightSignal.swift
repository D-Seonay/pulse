import Foundation

/// The night signals, in the order Apple Health reads them. Raw heart rate is only used for the lowest sleep heart rate: it is
/// only read over `heartRateHistoryDays` days and never wakes the app in the background.
public enum NightSignal: String, Sendable, CaseIterable {
    case sdnn
    case restingHeartRate
    case sleep
    case heartRate

    /// The days of raw heart rate read and kept: the current night, the 7 of the resting heart rate reference, and some margin.
    public static let heartRateHistoryDays = 10

    /// The days of HRV, resting heart rate and sleep read and kept for the luteal baseline (#278), when cycle tracking needs it:
    /// the luteal phases of the last two cycles, which start at most 58 days before the current cycle
    /// (`RecoveryCalculator.lutealBaselineReachDays`). At worst, day 47 of a cycle estimated at 40 days (end of the luteal phase,
    /// delay included): 46 + 58 = 104 days, and the first night starts the evening before. Raw heart rate is not in it: it is only
    /// used for the last 10 days.
    public static let cycleHistoryDays = 110

    /// True for the signals read up to `cycleHistoryDays` when the luteal baseline asks for it.
    public var servesCycleBaseline: Bool {
        self != .heartRate
    }

    /// The signals whose new sample must trigger a background read: all except raw heart rate, written several times an hour.
    public static var observed: [NightSignal] {
        allCases.filter { $0 != .heartRate }
    }

    public var kind: HealthSampleKind {
        switch self {
        case .sdnn: .sdnn
        case .restingHeartRate: .restingHeartRate
        case .heartRate: .heartRate
        case .sleep: .sleep
        }
    }
}
