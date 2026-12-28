import Foundation
import PulseContent
import PulseDomain
import PulseServices

/// Everything the mixed day needs from outside: its service, the bundled exercises (names, load kinds, increments) and the
/// state of the other sessions (one session at a time).
public struct MixedEnvironment {
    public var service: MixedSessionService
    public var content: ContentLibrary
    /// True if a strength session is in progress: the mixed day does not start on top of it.
    public var isStrengthSessionActive: @MainActor () -> Bool
    /// True if a run is in progress: the mixed day does not start on top of it.
    public var isRunActive: @MainActor () -> Bool

    public init(service: MixedSessionService, content: ContentLibrary = .bundled,
                isStrengthSessionActive: @escaping @MainActor () -> Bool = { false },
                isRunActive: @escaping @MainActor () -> Bool = { false }) {
        self.service = service
        self.content = content
        self.isStrengthSessionActive = isStrengthSessionActive
        self.isRunActive = isRunActive
    }

    /// « Course », « SkiErg »: the localized name of a step's exercise; its identifier if the catalog does not know it.
    func stepName(_ step: MixedStep) -> String {
        content.exercise(id: step.exerciseID)?.name.localized ?? step.exerciseID
    }

    /// A weighted station (sled, wall ball, farmer's carry): only these show a load, as `TemplateRules` only allows them one.
    func isWeighted(_ step: MixedStep) -> Bool {
        content.exercise(id: step.exerciseID)?.loadKind == .external
    }

    /// The −/+ step of the load keypad, in kilos.
    func increment(_ step: MixedStep) -> Double {
        content.exercise(id: step.exerciseID)?.defaultIncrementKg ?? 2.5
    }
}
