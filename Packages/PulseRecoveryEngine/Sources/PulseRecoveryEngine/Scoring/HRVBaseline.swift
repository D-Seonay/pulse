import Foundation

/// HRV baseline: median and median absolute deviation (MAD × 1.4826) of `ln(SDNN)` over the retained nights (spec §6.2, §6.3).
///
/// The median and the MAD ignore an outlier night (alcohol, illness, loosely worn watch): with 5 to 7 nights, a mean and a
/// standard deviation would shift and flatten the z-scores of the following days. The factor 1.4826 makes the MAD comparable
/// to a standard deviation on normal values.
public struct HRVBaseline: Sendable, Equatable {
    /// Minimum number of valid nights to build a baseline.
    public static let minimumNights = 5
    /// Floor of the spread in log units, to avoid an exploding z-score.
    public static let spreadFloor = 0.05
    /// The factor that makes the MAD comparable to a standard deviation.
    static let madScale = 1.4826
    /// A night with fewer SDNN samples than this in the sleep window is set aside from the baseline (night too short, watch
    /// removed): a single one-minute sample does not describe the night. Two, because the Apple Watch often takes only a few per
    /// night: a higher threshold would set aside too many ordinary nights.
    public static let minimumSamplesPerNight = 2

    /// The median of `ln(SDNN)`.
    public let center: Double
    /// The MAD of `ln(SDNN)` × 1.4826, at least `spreadFloor`.
    public let spread: Double
    public let nights: Int

    public init?(sdnnValuesMs: [Double]) {
        let logs = sdnnValuesMs.filter(Self.isValid).map { log($0) }
        guard logs.count >= Self.minimumNights else { return nil }
        let center = Self.median(logs)
        let mad = Self.median(logs.map { abs($0 - center) })
        self.center = center
        self.spread = max(mad * Self.madScale, Self.spreadFloor)
        self.nights = logs.count
    }

    /// True if the value is in `]0, 300]` ms.
    public static func isValid(sdnnMs: Double) -> Bool {
        sdnnMs > 0 && sdnnMs <= 300
    }

    /// True if the night has enough samples for the baseline; an unknown count (`nil`, fixtures and old data) passes.
    public static func isWellSampled(sampleCount: Int?) -> Bool {
        sampleCount.map { $0 >= minimumSamplesPerNight } ?? true
    }

    public func zScore(sdnnMs: Double) -> Double {
        (log(sdnnMs) - center) / spread
    }

    /// The typical SDNN of the baseline, in ms.
    public var typicalSDNNMs: Double {
        exp(center)
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}
