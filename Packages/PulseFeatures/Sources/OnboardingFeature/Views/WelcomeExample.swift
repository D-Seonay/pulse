import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The welcome screen example: a morning of moderate fatigue, the category where the engine really lightens the session
/// (fewer sets, longer rests). Fixed values, called « Exemple »: it is not the person's score.
enum WelcomeExample {
    static let score: Double = 58

    static var category: RecoveryCategory { RecoveryCategory(score: score) }

    static var sessionTitle: String {
        String(localized: "Séance du jour allégée", bundle: .module)
    }

    static var sessionDetail: String {
        String(localized: "Moins de séries, repos plus longs", bundle: .module)
    }

    /// « Exemple : récupération 58 sur 100, fatigue modérée. Séance du jour allégée : moins de séries, repos plus longs. »
    static var accessibilityLabel: String {
        let value = PulseSpoken.outOf(Int(score), 100)
        let name = category.localizedName.lowercased()
        let detail = sessionDetail.lowercased()
        return String(localized: "Exemple : récupération \(value), \(name). \(sessionTitle) : \(detail).", bundle: .module)
    }
}

/// The example card: the gauge, the category and the session it changes. A single element for VoiceOver.
struct WelcomeExampleCard: View {
    var body: some View {
        ObsidianCard {
            VStack(spacing: 6) {
                Text(String(localized: "Exemple", bundle: .module))
                    .pulseEyebrow()
                RecoveryGauge(score: WelcomeExample.score, category: WelcomeExample.category, style: .large,
                              cardColor: PulsePalette.surface, animatesReveal: false)
                    .foregroundStyle(PulsePalette.text)
                    .frame(maxWidth: 210)
                Text(WelcomeExample.category.localizedName)
                    .font(.system(.body, weight: .bold))
                    .foregroundStyle(WelcomeExample.category.tone.color(onOpal: false))
                Divider()
                    .overlay(PulsePalette.line)
                    .padding(.vertical, 6)
                OnboardingInfoRow(systemImage: "dumbbell.fill", title: WelcomeExample.sessionTitle,
                                  detail: WelcomeExample.sessionDetail)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WelcomeExample.accessibilityLabel)
    }
}
