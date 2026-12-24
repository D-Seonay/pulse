import PulseDomain
import SwiftUI

/// Turns per-muscle weights into levels 1 to 4 of the map, and levels into colors. Each case is a level:
/// `light` (1) to `maximum` (4).
public enum MuscleIntensity: Int, Sendable, CaseIterable, Comparable {
    case light = 1
    case moderate
    case strong
    case maximum

    /// Share of accent in the mix with `muscleOff` for levels 1 to 4. Level 1 comes out at 3:1 against the unlit gray
    /// (graphic element carrying information, WCAG 1.4.11); the mockup started from 0.32 / 0.56 / 0.80.
    static let accentShares = [0.5, 0.7, 0.85, 1]

    public static func < (lhs: MuscleIntensity, rhs: MuscleIntensity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Level = `max(1, ceil(poids / poidsMax × 4))`; `nil` for a zero weight or without a maximum weight.
    private static func level(weight: Double, heaviest: Double) -> Int? {
        guard heaviest > 0, weight > 0 else { return nil }
        return max(1, Int((weight * 4 / heaviest).rounded(.up)))
    }

    /// A region takes the highest level of the muscles that cover it.
    public static func levels(weights: [Muscle: Double]) -> [MuscleMapRegion: Int] {
        let heaviest = weights.values.max() ?? 0
        var levels: [MuscleMapRegion: Int] = [:]
        for (muscle, weight) in weights {
            guard let level = level(weight: weight, heaviest: heaviest) else { continue }
            for region in muscle.mapRegions {
                levels[region] = max(levels[region] ?? 0, level)
            }
        }
        return levels
    }

    /// The level of each worked muscle, by the same rule; used for the summary read by VoiceOver.
    public static func byMuscle(weights: [Muscle: Double]) -> [Muscle: MuscleIntensity] {
        let heaviest = weights.values.max() ?? 0
        return weights.reduce(into: [:]) { result, entry in
            if let level = level(weight: entry.value, heaviest: heaviest), let intensity = MuscleIntensity(rawValue: min(level, 4)) {
                result[entry.key] = intensity
            }
        }
    }

    /// The sRGB mix of the accent and `muscleOff` for this level (`color-mix(in srgb, accent n%, off)`).
    public static func color(level: Int, accent: PulseRGBA, off: PulseRGBA = PulsePalette.muscleOffRGBA) -> PulseRGBA {
        let share = accentShares[min(max(level, 1), accentShares.count) - 1]
        func mix(_ lit: Double, _ unlit: Double) -> Double { lit * share + unlit * (1 - share) }
        return PulseRGBA(
            red: mix(accent.red, off.red), green: mix(accent.green, off.green), blue: mix(accent.blue, off.blue)
        )
    }
}

public extension MuscleIntensity {
    /// The color of this level in both appearances: the theme accent mixed with the light or dark `muscleOff`.
    static func color(level: Int, accent: PulseTone) -> Color {
        Color(light: color(level: level, accent: accent.light, off: PulsePalette.muscleOffLightRGBA),
              dark: color(level: level, accent: accent.dark))
    }
}

private extension PulseRGBA {
    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        opacity = 1
    }
}
