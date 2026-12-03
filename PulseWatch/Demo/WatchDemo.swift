#if DEBUG
import Foundation
import PulseWatchLink

/// Le mode de démonstration des tests d'interface (`PulseWatchUITests`), en Debug seulement : lancée avec `-PulseWatchDemo`, l'app
/// construit son modèle sur les doublures de `PulseWatchLink` au lieu de WatchConnectivity et HealthKit. `-PulseWatchDemo idle` :
/// l'iPhone n'a aucune séance ; `-PulseWatchDemo set` (ou l'argument seul) : la série 2 à faire, et « Valider » mène au repos.
enum WatchDemo {
    static let argument = "-PulseWatchDemo"

    /// Le modèle de démonstration, nil sans l'argument.
    @MainActor
    static func model(arguments: [String] = ProcessInfo.processInfo.arguments) -> WatchSessionModel? {
        guard let index = arguments.firstIndex(of: argument) else { return nil }
        let idle = arguments.indices.contains(index + 1) && arguments[index + 1] == "idle"
        let link = StubWatchPhoneLink(isReachable: true) { message in reply(to: message, idle: idle) }
        return WatchSessionModel(
            link: link, workout: StubWatchWorkout(heartRates: [128]), haptics: StubWatchHaptics(),
            announcer: VoiceOverAnnouncer(), now: Date.init, sleep: { try await Task.sleep(for: $0) }
        )
    }

    /// L'iPhone simulé : l'état demandé est la série 2, une validation répond par le repos, les autres commandes par la série
    /// suivante. Chaque réponse porte une révision plus récente que la précédente.
    private static func reply(to message: WatchMessage, idle: Bool) -> WatchMessage? {
        guard !idle else { return .state(nil) }
        switch message {
        case .requestState:
            return .state(WatchSamples.setState(revision: .now))
        case .command(.validate, _):
            return .state(WatchSamples.restState(revision: .now))
        case .command:
            return .state(WatchSamples.state(current: WatchSamples.bench(number: 3, id: WatchSamples.nextSetID), revision: .now))
        case .state, .workoutReport, .deleteWorkout:
            return nil
        }
    }
}
#endif
