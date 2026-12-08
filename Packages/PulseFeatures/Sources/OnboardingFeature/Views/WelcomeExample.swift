import PulseDesignSystem
import PulseDomain
import SwiftUI

/// L'exemple de l'écran de bienvenue : un matin de fatigue modérée, la catégorie où le moteur allège vraiment la séance
/// (moins de séries, repos allongés). Des valeurs fixes, dites « Exemple » : ce n'est pas le score de la personne.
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

/// La carte d'exemple : la jauge, la catégorie et la séance qu'elle change. Un seul élément pour VoiceOver.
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
