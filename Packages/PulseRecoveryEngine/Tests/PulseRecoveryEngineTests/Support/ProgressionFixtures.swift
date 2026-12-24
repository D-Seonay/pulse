import Foundation
import PulseDomain
@testable import PulseRecoveryEngine

extension ProgressionPolicy {
    /// Policy where the increase is allowed.
    static let open = ProgressionPolicy(allowsIncrease: true)
    /// Policy where the increase is refused (fatigue, estimated score…).
    static let closed = ProgressionPolicy(allowsIncrease: false)
}

extension DailyRecovery {
    /// Measured score, calibrated (unless `calibrating` gives the number of nights), with its missing factors.
    static func measured(score: Double, missing: [Factor] = [], calibrating nights: Int? = nil) -> DailyRecovery {
        DailyRecovery(day: TestCalendar.day(2026, 11, 2), score: score, category: RecoveryCategory(score: score),
                      isEstimated: false, missingFactors: missing,
                      calibration: nights.map { .calibrating(nights: $0) } ?? .ready,
                      createdAt: TestCalendar.day(2026, 11, 2), updatedAt: TestCalendar.day(2026, 11, 2))
    }

    /// Score estimated from the check-in.
    static func estimated(score: Double) -> DailyRecovery {
        DailyRecovery(day: TestCalendar.day(2026, 11, 2), score: score, category: RecoveryCategory(score: score),
                      isEstimated: true, calibration: .ready,
                      createdAt: TestCalendar.day(2026, 11, 2), updatedAt: TestCalendar.day(2026, 11, 2))
    }
}
