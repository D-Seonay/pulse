import Foundation
import PulseServices
import TrainFeature

/// Tout ce dont l'onglet Stats a besoin du dehors : le calcul des six vues, l'environnement de l'onglet Séance (pour la fiche
/// d'un exercice) et l'horloge.
public struct StatsEnvironment: Sendable {
    public var service: StatsService
    public var train: TrainEnvironment
    public var calendar: Calendar
    public var now: @Sendable () -> Date
    /// Les nuits du cache, pour l'écran Nuit ouvert depuis la carte Sommeil.
    public var nights: NightDetailService
    /// L'âge de forme de la vue Biométrie : la VO2 max d'Apple Santé, lue à la demande.
    public var fitnessAge: FitnessAgeService

    public init(service: StatsService, train: TrainEnvironment, calendar: Calendar, now: @escaping @Sendable () -> Date,
                nights: NightDetailService, fitnessAge: FitnessAgeService) {
        self.fitnessAge = fitnessAge
        self.service = service
        self.train = train
        self.calendar = calendar
        self.now = now
        self.nights = nights
    }
}

/// Les six vues du sélecteur de l'onglet Stats (spec M7 §5, Séances ajoutée d'après Overload).
public enum StatsView: String, CaseIterable, Sendable, Identifiable {
    case load
    case biometry
    case muscles
    case attendance
    case sessions
    case records

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .load: String(localized: "Charge", bundle: .module)
        case .biometry: String(localized: "Biométrie", bundle: .module)
        case .muscles: String(localized: "Muscles", bundle: .module)
        case .attendance: String(localized: "Assiduité", bundle: .module)
        case .sessions: String(localized: "Séances", bundle: .module)
        case .records: String(localized: "Records", bundle: .module)
        }
    }
}
