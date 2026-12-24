import Foundation

/// The RPE of a run or a ride read from Apple Health, estimated from the average heart rate (spec M6 §3).
public enum EstimatedRPE {
    /// The max heart rate used without a birth date.
    static let defaultMaxHeartRate = 190.0

    /// Tanaka max heart rate: 208 - 0.7 × age; `defaultMaxHeartRate` without a birth date.
    public static func maxHeartRate(birthDate: Date?, at date: Date, calendar: Calendar) -> Double {
        guard let birthDate, let age = calendar.dateComponents([.year], from: birthDate, to: date).year, age > 0 else {
            return defaultMaxHeartRate
        }
        return 208 - 0.7 * Double(age)
    }

    /// 2 up to 50% of max heart rate, then +1 per 10 points up to 60%, +1 per 5 points up to 95%, 10 beyond; rounded to the
    /// half point. `nil` without a heart rate.
    public static func rpe(averageHeartRate: Double?, maxHeartRate: Double) -> Double? {
        guard let averageHeartRate, averageHeartRate > 0, maxHeartRate > 0 else { return nil }
        let share = averageHeartRate / maxHeartRate
        let raw = switch share {
        case ..<0.5: 2.0
        case ..<0.6: 2 + (share - 0.5) * 10
        case ..<0.95: 3 + (share - 0.6) * 20
        default: 10.0
        }
        return min(10, max(2, (raw * 2).rounded() / 2))
    }
}
