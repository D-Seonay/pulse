import AppIntents
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TodayFeature

/// « Quel est mon score de récupération ? »: reads today's score already computed and saved by Pulse, without opening the app,
/// and says it with its state. The score comes from Apple Health data: as for the rest of the app, nothing is shown or said on a
/// locked iPhone without unlocking (Face ID or passcode).
struct RecoveryScoreIntent: AppIntent {
    static let title: LocalizedStringResource = "Score de récupération"
    static let description = IntentDescription("Dit ton score de récupération du jour et ton état, sans ouvrir Pulse.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Dependency private var dependencies: AppDependencies

    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        // With no open store, « pas encore prêt » would be wrong: the score exists, it is not readable (#216).
        if let refusal = dependencies.storageRefusal {
            return .result(dialog: IntentDialog("\(refusal)"), view: RecoveryScoreSnippet(recovery: nil, reply: refusal))
        }
        let now = dependencies.now()
        let calendar = dependencies.calendar
        let dayStart = calendar.startOfDay(for: now)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? now
        let recoveries = try await dependencies.recovery.dailyRecoveries(from: dayStart, to: dayEnd)
        let recovery = ShortcutText.todaysRecovery(recoveries, now: now, calendar: calendar)
        // The calibration marker as Today says it to VoiceOver (« en calibration, 9 nuits »).
        let calibration = recovery.flatMap(FactorFormatter.spokenMarker(for:))
        let reply = ShortcutText.recoveryScore(recovery, calibration: calibration)
        return .result(dialog: IntentDialog("\(reply)"), view: RecoveryScoreSnippet(recovery: recovery, reply: reply))
    }
}

/// Under Siri's answer: the score, its state and its marker as on Today, and « Voir pourquoi » which opens the app's
/// « Pourquoi » screen.
private struct RecoveryScoreSnippet: View {
    let recovery: DailyRecovery?
    let reply: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let recovery {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(Int(recovery.score.rounded()))")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recovery.category.localizedName)
                            .font(.headline)
                        // « Estimé » or « En calibration (9 nuits) », as on the Today card.
                        if let marker = FactorFormatter.marker(for: recovery) {
                            Text(marker)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(reply)
            } else {
                Text(reply)
                    .font(.headline)
            }
            Button(intent: OpenWhyIntent()) {
                Label(recovery == nil ? String(localized: "Ouvrir Pulse") : String(localized: "Voir pourquoi"),
                      systemImage: recovery == nil ? "arrow.up.forward.app" : "info.circle")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
}
