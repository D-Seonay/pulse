import PulseWatchLink
import SwiftUI

/// Les lignes d'état sous les commandes (spec V2c §4.1 et §4.4) : « iPhone injoignable » avec sa raison quand les commandes sont
/// grisées, l'erreur du dernier envoi (« Non envoyé », « Mets Pulse à jour… ») et, Santé refusée, la ligne qui dit que la montre
/// ne vibre pas poignet baissé.
struct SessionStatusView: View {
    let model: WatchSessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !model.isReachable {
                VStack(alignment: .leading, spacing: 2) {
                    Label(WatchSessionText.unreachable, systemImage: "iphone.slash")
                        .font(.footnote.weight(.semibold))
                    Text(WatchSessionText.unreachableReason)
                        .font(.footnote)
                        .foregroundStyle(WatchStyle.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            if let error = model.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.footnote.weight(.semibold))
            }
            if model.healthAuthorization == .denied {
                Text(WatchSessionText.healthDenied)
                    .font(.footnote)
                    .foregroundStyle(WatchStyle.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// « ♥ 128   24:13 » : la FC de la séance HealthKit et la durée de la séance, comptée par le système (`Text(timerInterval:)`).
/// `startedAt` nil : pas de durée (écran toujours allumé, sans secondes qui défilent).
struct SessionFooter: View {
    let heartRate: Double?
    let startedAt: Date?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let heartRate {
                Text(WatchSessionText.heartRate(heartRate))
                    .accessibilityLabel(WatchSessionText.spokenHeartRate(heartRate))
            }
            Spacer(minLength: 4)
            if let startedAt {
                let interval = startedAt...max(startedAt, .distantFuture)
                Text(timerInterval: interval, countsDown: false)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel(WatchSessionText.sessionDuration)
                    .accessibilityValue(Text(timerInterval: interval, countsDown: false))
            }
        }
        .font(.footnote.monospacedDigit())
        .foregroundStyle(WatchStyle.secondary)
    }
}
