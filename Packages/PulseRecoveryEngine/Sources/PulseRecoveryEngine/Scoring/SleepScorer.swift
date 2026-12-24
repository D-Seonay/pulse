import PulseDomain

/// Sleep score: duration (70) and deep sleep share (30); duration alone (100) without stages (requirements §4.4, spec §6.1).
/// Duration is measured against `targetMinutes`, the profile's sleep goal (8 h by default).
public enum SleepScorer {
    static let targetDeepRatio = 0.20

    public static func score(asleepMinutes: Int, deepMinutes: Int?, targetMinutes: Int = SleepGoal.defaultMinutes) -> Double {
        guard asleepMinutes > 0 else { return 0 }
        let duration = min(1, Double(asleepMinutes) / Double(targetMinutes))
        guard let deepMinutes else { return duration * 100 }
        let deepRatio = Double(deepMinutes) / Double(asleepMinutes)
        return duration * 70 + min(1, deepRatio / targetDeepRatio) * 30
    }
}
