/// A physiological factor that goes into the recovery score.
public enum Factor: String, Sendable, Codable, CaseIterable {
    case hrv
    case restingHeartRate
    case sleep
}
