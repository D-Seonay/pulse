import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The session card while a training break covers today: no session to start and nothing missed, just the end of the break
/// and a way back.
struct PauseSessionContent: View {
    let pause: TrainingBreak
    let now: Date
    let calendar: Calendar
    let error: String?
    let isBusy: Bool
    /// Ends the break; `nil` when the screen cannot write it.
    let onResume: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "En pause", bundle: .module))
                    .pulseEyebrow()
                Label {
                    Text(TrainingBreakText.name(of: pause.reason))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                } icon: {
                    Image(systemName: TrainingBreakText.icon(of: pause.reason))
                        .foregroundStyle(PulsePalette.text2)
                }
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(TodayIdentifiers.pauseTitle)
            }
            Text(TrainingBreakText.span(of: pause, now: now, calendar: calendar))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
            if let onResume {
                Button(String(localized: "Reprendre aujourd'hui", bundle: .module), action: onResume)
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(isBusy)
                    .accessibilityIdentifier(TodayIdentifiers.pauseResume)
                    .accessibilityHint(String(localized: "Arrête la pause : la séance du jour revient", bundle: .module))
            }
            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.bad)
            }
        }
        .pulseAnnounceError(error)
    }

    /// A word for the reason, then what the break keeps safe.
    private var message: String {
        switch pause.reason {
        case .vacation: String(localized: "Profite. Ta série t'attend, rien ne compte comme manqué.", bundle: .module)
        case .illness: String(localized: "Repose-toi. Ta série t'attend, et la reprise se fera en douceur.", bundle: .module)
        case .personal: String(localized: "Prends le temps qu'il faut. Ta série t'attend, rien ne compte comme manqué.",
                               bundle: .module)
        }
    }
}
