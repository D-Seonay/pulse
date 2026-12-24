import Foundation
import PulseServices

/// The texts of « Tenir compte de mon cycle » (#243). Sober: Pulse is neither a medical tool nor a cycle tracker, it never says
/// the phase, only what it reads and what it does with it.
enum CycleSettingsText {
    static var title: String { String(localized: "Tenir compte de mon cycle", bundle: .module) }

    /// Under the switch on the Apple Health page.
    static var explanation: String {
        String(localized: """
            En phase lutéale, la VFC baisse souvent et la FC au repos monte. Pulse compare alors tes nuits à celles de tes \
            cycles précédents, d'après les règles notées dans Apple Santé, pour ne pas alléger ta séance à tort. C'est une \
            estimation, pas un suivi du cycle ; rien ne quitte ton iPhone.
            """, bundle: .module)
    }

    /// Under sex, in « Mon profil », when the female figure is chosen.
    static var profileOffer: String {
        String(localized: """
            Facultatif : Pulse peut lire les règles notées dans Apple Santé pour ne pas prendre ta phase lutéale pour de la \
            fatigue.
            """, bundle: .module)
    }

    /// What the periods read say, setting on: displayed and spoken by VoiceOver.
    static func reading(_ reading: CycleReading, calendar: Calendar, today: Date) -> (text: String, spoken: String) {
        switch reading {
        case .noData:
            let text = String(localized: """
                Aucune règle lue dans Apple Santé : le score se calcule comme d'habitude. Pour vérifier l'accès : Santé → \
                Partage → Apps → Pulse.
                """, bundle: .module)
            return (text, text)
        case .unreadable:
            let text = String(localized: "Pulse n'a pas pu lire Apple Santé : le score se calcule comme d'habitude.", bundle: .module)
            return (text, text)
        case .lastPeriod(let start, let estimatesPhase):
            let shown = ProfileText.shortDate(start, calendar: calendar, today: today)
            let spoken = ProfileText.spokenDate(start, calendar: calendar, today: today)
            guard estimatesPhase else {
                return (String(localized: "Dernières règles lues le \(shown), trop anciennes : le score se calcule comme d'habitude.",
                               bundle: .module),
                        String(localized: "Dernières règles lues le \(spoken), trop anciennes : le score se calcule comme d'habitude.",
                               bundle: .module))
            }
            return (String(localized: "Dernières règles lues le \(shown)", bundle: .module),
                    String(localized: "Dernières règles lues le \(spoken)", bundle: .module))
        }
    }
}
