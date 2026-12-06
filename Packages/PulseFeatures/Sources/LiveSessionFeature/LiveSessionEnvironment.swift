import Foundation
import PulseDomain
import PulseServices
import SupplementsFeature
import TrainFeature

/// Tout ce dont la séance en direct a besoin du dehors : le service de la séance en cours, l'environnement de l'onglet Séance
/// (bibliothèque en mode choix, fiche d'un exercice), l'autorisation des notifications, les compléments du récap et l'horloge.
public struct LiveSessionEnvironment: Sendable {
    public var service: ActiveSessionService
    public var train: TrainEnvironment
    public var notifications: any NotificationAuthorizing
    /// Les compléments « autour de la séance » du récap ; `nil` pour une séance saisie après coup, et dans les tests.
    public var supplements: SupplementsEnvironment?
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// La demande de note au récap d'une séance terminée ; `nil` pour une saisie après coup, dans les tests et les modes des
    /// tests d'interface.
    public var reviewPrompt: ReviewPrompt?
    /// Ce qui ne se dit qu'une fois par appareil : l'avis « notifications désactivées ». En mémoire par défaut (tests, aperçus,
    /// séance saisie après coup, qui ne demande rien).
    public var once: any OnceLog
    /// La FC du compte rendu de la montre pour le récap ; `nil` sans montre, pour une saisie après coup et dans les tests.
    public var heartRates: (any WatchHeartRateSource)?
    /// La veille de l'écran, l'orientation et le réglage du minuteur de repos en plein écran ; l'iPhone par défaut.
    public var restScreen: RestScreenControl
    /// « Son de fin de repos » et « Bips 3-2-1 », réglés par appareil ; en mémoire par défaut (tests, aperçus, séance saisie
    /// après coup, qui n'a pas de repos).
    public var soundPreferences: any RestSoundPreferencesStore

    public init(service: ActiveSessionService, train: TrainEnvironment, notifications: any NotificationAuthorizing,
                supplements: SupplementsEnvironment? = nil, calendar: Calendar, now: @escaping @Sendable () -> Date,
                reviewPrompt: ReviewPrompt? = nil, once: any OnceLog = InMemoryOnceLog(),
                heartRates: (any WatchHeartRateSource)? = nil,
                restScreen: RestScreenControl = .system,
                soundPreferences: any RestSoundPreferencesStore = InMemoryRestSoundPreferencesStore()) {
        self.service = service
        self.train = train
        self.notifications = notifications
        self.supplements = supplements
        self.calendar = calendar
        self.now = now
        self.reviewPrompt = reviewPrompt
        self.once = once
        self.heartRates = heartRates
        self.restScreen = restScreen
        self.soundPreferences = soundPreferences
    }
}
