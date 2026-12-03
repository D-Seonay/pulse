import Foundation
import HealthKit

/// L'ouverture de l'app montre au début d'une séance (spec V2c §4.2). Elle ne bloque jamais : l'appel part et rend la main, un
/// échec est noté au journal et la séance continue sans la montre.
protocol WatchAppLaunching: Sendable {
    func launchWatchApp()
}

/// `startWatchApp` d'Apple Santé, avec la configuration de la séance HealthKit de la montre : musculation, en intérieur. Le
/// système ouvre ou réveille l'app montre et lui passe la configuration ; elle ouvre alors sa séance et demande l'état. Aucun
/// droit propre à cet appel (spec §12, vérification b). `HKHealthStore` est thread-safe, d'où `@unchecked Sendable` ; il est
/// gardé pour que la demande vive jusqu'à sa réponse.
final class HealthKitWatchAppLauncher: WatchAppLaunching, @unchecked Sendable {
    private let store = HKHealthStore()

    func launchWatchApp() {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        store.startWatchApp(with: configuration) { _, error in
            if let error { logger.failure("App montre non ouverte au début de la séance", error) }
        }
    }
}

/// Sans montre (tests, aperçus, modes des tests d'interface) : rien.
struct NoWatchAppLauncher: WatchAppLaunching {
    func launchWatchApp() {}
}
