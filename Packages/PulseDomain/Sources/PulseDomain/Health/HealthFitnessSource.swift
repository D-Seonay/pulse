import Foundation

/// Reads VO2 max from Apple Health, for the fitness age. Implemented by `PulseHealth`; separate from `HealthSampleSource`:
/// VO2 max is read on demand, with no cache or anchor.
public protocol HealthFitnessSource: Sendable {
    /// True as long as reading VO2 max has never been requested on this device: an install from before the fitness age requested
    /// the other types, not this one. HealthKit never says whether reading is granted.
    func needsVO2MaxAuthorization() async -> Bool

    /// VO2 max measurements between `from` and `to`, in mL/kg/min, dated at their end. Empty without data or if reading is denied.
    func vo2MaxSamples(from: Date, to: Date) async throws -> [TimedSample]
}
