import PulseDomain
import SwiftUI

/// The name and pattern of a sleep stage, shared by the Night screen and the Stats bars. No color: each stage has its own
/// ink pattern (`InkPattern`), readable in light and dark and with color blindness. The name is always written next to it.
public extension SleepStage {
    /// The hypnogram rows, from top to bottom.
    static let chartOrder: [SleepStage] = [.awake, .rem, .core, .deep]

    var displayName: String {
        switch self {
        case .deep: String(localized: "Profond", bundle: .module)
        case .core: String(localized: "Léger", bundle: .module)
        case .rem: String(localized: "Paradoxal", bundle: .module)
        case .awake: String(localized: "Éveil", bundle: .module)
        case .asleepUnspecified: String(localized: "Endormi", bundle: .module)
        case .inBed: String(localized: "Au lit", bundle: .module)
        }
    }

    /// The ink pattern of the stage, the same in the hypnogram, a night's breakdown and the Stats bars: deep is solid, light is
    /// a dot halftone, REM is hatching, awake is an empty outline; time with no stage is in pale ink.
    var inkPattern: InkPattern {
        switch self {
        case .deep: .solid
        case .core: .dots
        case .rem: .hatch
        case .awake: .outline
        case .asleepUnspecified, .inBed: .faded
        }
    }
}
