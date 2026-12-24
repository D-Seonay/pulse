import Foundation

/// Reads the periods logged in Apple Health (menstrual flow), for the « Tenir compte de mon cycle » setting (#243).
/// Implemented by `PulseHealth`; separate from `HealthSampleSource`: menstrual flow is only requested from whoever turns the
/// setting on, and read on demand, with no cache or anchor. Nothing that is read leaves the iPhone.
public protocol HealthCycleSource: Sendable {
    /// Requests read access to menstrual flow only: the iOS sheet shows only that. HealthKit never says whether it is granted; the
    /// call only fails if Apple Health is unavailable.
    func requestMenstrualFlowAuthorization() async throws

    /// The days when periods are logged between `from` and `to` (a flow is set, « aucun » excluded), dated at the start of each
    /// sample. Empty without data or if reading is denied.
    func menstrualFlowDays(from: Date, to: Date) async throws -> [Date]
}
