/// Les jeux de données nommés de la fausse source Apple Santé, utilisés par les tests, les aperçus et le test d'interface.
public enum HealthScenario: String, CaseIterable, Sendable {
    /// Nuit du jour excellente, ligne de base complète : score optimal.
    case goodNight
    /// Nuit du jour courte et agitée : fatigue modérée.
    case badNight
    /// Comme `goodNight`, sans mesure de VFC.
    case missingHRV
    /// Seulement les trois dernières nuits, montre portée mais suivi du sommeil éteint : ni ligne de base ni sommeil, check-in
    /// demandé.
    case threeNights
    /// Le sommeil de l'iPhone, sans montre : 60 nuits de sommeil, ni VFC ni FC de repos. Score mesuré sur le sommeil seul.
    case sleepOnly
    /// Aucune donnée.
    case noData
}
