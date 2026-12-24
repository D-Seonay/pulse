import Foundation
import PulseDomain
import SwiftData

@Model
public final class StoredDailyRecovery {
    public var id: UUID = UUID()
    public var day: Date = Date()
    public var score: Double = 0
    public var category: String = RecoveryCategory.normal.rawValue
    public var isEstimated: Bool = false
    public var hrvScore: Double?
    public var restingHeartRateScore: Double?
    public var sleepScore: Double?
    // The six raw Apple Health values (sdnnMs through deepMinutes) have not been written since M8a: they live
    // in `StoredRecoveryReading`, locally. The fields stay for CloudKit, which only accepts additions.
    public var sdnnMs: Double?
    public var sdnnBaselineMs: Double?
    public var restingHeartRate: Double?
    public var restingHeartRateBaseline: Double?
    public var asleepMinutes: Int?
    public var deepMinutes: Int?
    public var missingFactors: Data?
    public var calibration: Data?
    public var adjustments: Data?
    public var frozenAt: Date?
    public var originalSessionChosen: Bool?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?
    /// The civil day, « 2026-11-27 », added in V9: `nil` for a row written before, or by an older version of the app
    /// on another device; its key is then derived from `day`.
    public var dayKey: String?

    public init(_ recovery: DailyRecovery) {
        id = recovery.id
        createdAt = recovery.createdAt
        apply(recovery)
    }

    public func apply(_ recovery: DailyRecovery) {
        day = recovery.day
        score = recovery.score
        category = recovery.category.rawValue
        isEstimated = recovery.isEstimated
        hrvScore = recovery.hrvScore
        restingHeartRateScore = recovery.restingHeartRateScore
        sleepScore = recovery.sleepScore
        missingFactors = CodableColumn.encode(recovery.missingFactors)
        calibration = CodableColumn.encode(recovery.calibration)
        adjustments = CodableColumn.encode(recovery.adjustments)
        frozenAt = recovery.frozenAt
        originalSessionChosen = recovery.originalSessionChosen
        updatedAt = recovery.updatedAt
    }

    /// Clears the six raw values: call once they are written in the local store.
    public func clearHealthValues() {
        sdnnMs = nil
        sdnnBaselineMs = nil
        restingHeartRate = nil
        restingHeartRateBaseline = nil
        asleepMinutes = nil
        deepMinutes = nil
    }

    /// Reads back the six raw fields of old rows, not yet moved to the local store.
    public func toDomain() -> DailyRecovery {
        DailyRecovery(id: id, day: day, score: score, category: .stored(category, default: .normal), isEstimated: isEstimated,
                      hrvScore: hrvScore, restingHeartRateScore: restingHeartRateScore, sleepScore: sleepScore, sdnnMs: sdnnMs,
                      sdnnBaselineMs: sdnnBaselineMs, restingHeartRate: restingHeartRate,
                      restingHeartRateBaseline: restingHeartRateBaseline,
                      asleepMinutes: asleepMinutes, deepMinutes: deepMinutes,
                      missingFactors: CodableColumn.decode([Factor].self, from: missingFactors, default: []),
                      calibration: CodableColumn.decode(CalibrationState.self, from: calibration, default: .ready),
                      adjustments: CodableColumn.decodeList(SessionAdjustment.self, from: adjustments),
                      frozenAt: frozenAt, originalSessionChosen: originalSessionChosen, createdAt: createdAt, updatedAt: updatedAt)
    }
}
