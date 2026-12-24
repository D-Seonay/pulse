import Foundation

/// A dated numeric value, as read from Apple Health (SDNN in ms, resting heart rate in bpm).
public struct TimedSample: Sendable, Equatable, Codable {
    public var date: Date
    public var value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }
}
