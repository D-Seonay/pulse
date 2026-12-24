import Foundation

public protocol RecoveryRepository: Sendable {
    func dailyRecoveries(from: Date, to: Date) async throws -> [DailyRecovery]
    /// Replaces the record of the same local day, if any.
    func save(_ recovery: DailyRecovery) async throws
    func checkIns(from: Date, to: Date) async throws -> [CheckIn]
    func save(_ checkIn: CheckIn) async throws
    /// Adds the stage minutes of the cached nights to the raw values saved before they existed: only if the
    /// night has stages, the day's record has none and its total asleep and deep still equal those of
    /// the night (the stages then add up to the saved total). The score and the other values do not move.
    func backfillSleepStages(_ nights: [NightSample]) async throws
}
