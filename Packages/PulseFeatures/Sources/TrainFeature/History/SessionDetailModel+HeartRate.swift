import Foundation
import PulseDomain
import PulseServices

extension SessionDetailModel {
    /// « FC moyenne 118 · max 162 » ; `nil` sans FC lue.
    public var heartRateText: String? {
        heartRate.flatMap(HeartRateText.line)
    }

    /// « Fréquence cardiaque moyenne 118 battements par minute, maximale 162 », pour VoiceOver.
    public var heartRateSpokenText: String? {
        heartRate.flatMap(HeartRateText.spoken)
    }

    #if DEBUG
    /// Pour les aperçus, qui n'ont pas d'Apple Santé.
    func showHeartRateForPreview(_ summary: WorkoutHeartRateSummary) {
        heartRate = summary
    }
    #endif

    /// Lit dans Apple Santé la FC de l'entraînement lié à la séance : le détail s'affiche d'abord,
    /// la FC le rejoint. Sans entraînement lié, rien n'est lu.
    func loadHeartRate() async {
        guard let id = session?.healthKitUUID.flatMap(UUID.init(uuidString:)),
              let health = environment.activeSession.health else { return }
        heartRate = await health.heartRateSummary(workoutID: id)
    }
}
