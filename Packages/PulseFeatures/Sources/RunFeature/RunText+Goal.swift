import Foundation
import PulseDesignSystem
import PulseDomain

extension RunText {
    /// What is left of the goal, beside the progress bar: « reste 5:45 », « reste 0,62 km », then « Objectif atteint »; `nil` with
    /// no goal, or with a distance goal and no distance yet.
    static func goalLeft(_ launch: RunLaunch, movingSeconds: Double, distanceMeters: Double?) -> String? {
        guard let left = left(launch, movingSeconds: movingSeconds, distanceMeters: distanceMeters) else { return nil }
        switch left {
        case .reached: return String(localized: "Objectif atteint", bundle: .module)
        case .seconds(let seconds): return String(localized: "reste \(elapsed(seconds: seconds))", bundle: .module)
        case .meters(let meters): return String(localized: "reste \(liveDistance(meters))", bundle: .module)
        }
    }

    /// The same for VoiceOver: « Reste 5 minutes 45 », « Reste 0,6 kilomètre », « Objectif atteint ».
    static func goalLeftSpoken(_ launch: RunLaunch, movingSeconds: Double, distanceMeters: Double?) -> String? {
        guard let left = left(launch, movingSeconds: movingSeconds, distanceMeters: distanceMeters) else { return nil }
        switch left {
        case .reached: return String(localized: "Objectif atteint", bundle: .module)
        case .seconds(let seconds): return String(localized: "Reste \(elapsedSpoken(seconds: seconds))", bundle: .module)
        case .meters(let meters):
            return String(localized: "Reste \(PulseSpoken.kilometres(meters / 1_000))", bundle: .module)
        }
    }

    private enum GoalLeft {
        case reached
        case seconds(Int)
        case meters(Double)
    }

    private static func left(_ launch: RunLaunch, movingSeconds: Double, distanceMeters: Double?) -> GoalLeft? {
        guard let progress = launch.targetProgress(movingSeconds: movingSeconds, distanceMeters: distanceMeters) else { return nil }
        if progress >= 1 { return .reached }
        if let minutes = launch.targetMinutes, minutes > 0 {
            return .seconds(Int((Double(minutes) * 60 - movingSeconds).rounded(.up)))
        }
        if let km = launch.targetKm, let distanceMeters { return .meters(km * 1_000 - distanceMeters) }
        return nil
    }
}
