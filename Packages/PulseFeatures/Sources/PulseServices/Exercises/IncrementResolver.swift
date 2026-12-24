import Foundation
import PulseDomain

/// The progression step of an exercise's load.
public enum IncrementResolver {
    /// The exercise's setting if it exists; otherwise the smaller of the exercise's default increment and the profile's
    /// (lower body for `.lower`, upper body otherwise); without a profile, the default increment. In pounds, the catalog
    /// increment becomes its round step in pounds (`WeightUnitDefaults.catalogIncrementKg`); a custom exercise's stays as is.
    public static func increment(for info: ExerciseInfo, settings: ExerciseSettings?, profile: UserProfile?) -> Double {
        if let chosen = settings?.incrementKg { return chosen }
        guard let profile else { return info.defaultIncrementKg }
        let preferred = info.region == .lower ? profile.lowerIncrementKg : profile.upperIncrementKg
        // The round step in pounds only applies to the catalog: a custom exercise's step was set as is.
        let fallback = if case .content = info.reference {
            WeightUnitDefaults.catalogIncrementKg(info.defaultIncrementKg, in: profile.weightUnit)
        } else {
            info.defaultIncrementKg
        }
        return min(fallback, preferred)
    }
}
