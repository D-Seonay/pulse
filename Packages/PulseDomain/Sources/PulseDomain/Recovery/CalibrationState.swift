/// State of the HRV baseline: calibrating while fewer than 14 nights are available (spec §6.3).
public enum CalibrationState: Sendable, Equatable, Codable {
    case calibrating(nights: Int)
    case ready
}
