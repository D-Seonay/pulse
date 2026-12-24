import Foundation
import PulseDomain
import PulseRecoveryEngine

extension DailyRecovery {
    /// The score measured before the morning feeling: the stored sub-scores, weighted as in the computation; `nil` for an
    /// estimated score.
    public var measuredScore: Double? {
        guard !isEstimated else { return nil }
        let present: [(factor: Factor, score: Double)] = Factor.allCases.compactMap { factor in
            guard !missingFactors.contains(factor) else { return nil }
            let score: Double? = switch factor {
            case .hrv: hrvScore
            case .restingHeartRate: restingHeartRateScore
            case .sleep: sleepScore
            }
            return score.map { (factor, $0) }
        }
        return present.isEmpty ? nil : RecoveryCalculator.weightedScore(present)
    }

    /// What the feeling `checkIn` changes in this measured score; `nil` for an estimated score or without a check-in.
    public func feeling(_ checkIn: CheckIn?) -> FeelingAdjustment.Result? {
        guard let checkIn, let measuredScore else { return nil }
        return FeelingAdjustment.apply(measured: measuredScore, checkInScore: CheckInScorer.score(checkIn.answers))
    }
}
