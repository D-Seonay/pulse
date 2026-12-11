import Foundation

/// Les signaux de la nuit, dans l'ordre de lecture d'Apple Santé. La fréquence cardiaque brute ne sert qu'à la FC la plus basse
/// du sommeil : elle n'est lue que sur `heartRateHistoryDays` jours et ne réveille jamais l'app en arrière-plan.
public enum NightSignal: String, Sendable, CaseIterable {
    case sdnn
    case restingHeartRate
    case sleep
    case heartRate

    /// Les jours de fréquence cardiaque brute lus et gardés : la nuit du jour, les 7 de la référence de FC de repos, et de la marge.
    public static let heartRateHistoryDays = 10

    /// Les jours de VFC, de FC au repos et de sommeil lus et gardés pour la ligne de base lutéale (#278), quand le suivi du cycle
    /// en a besoin : les phases lutéales des deux derniers cycles, qui commencent au plus 58 jours avant le cycle en cours
    /// (`RecoveryCalculator.lutealBaselineReachDays`). Au pire, le jour 47 d'un cycle estimé à 40 jours (fin de la phase
    /// lutéale, retard compris) : 46 + 58 = 104 jours, et la première nuit commence la veille au soir. La fréquence cardiaque
    /// brute n'y est pas : elle ne sert qu'aux 10 derniers jours.
    public static let cycleHistoryDays = 110

    /// Vrai pour les signaux lus jusqu'à `cycleHistoryDays` quand la ligne de base lutéale le demande.
    public var servesCycleBaseline: Bool {
        self != .heartRate
    }

    /// Les signaux dont un nouvel échantillon doit déclencher une lecture en arrière-plan : tous sauf la fréquence cardiaque
    /// brute, écrite plusieurs fois par heure.
    public static var observed: [NightSignal] {
        allCases.filter { $0 != .heartRate }
    }

    public var kind: HealthSampleKind {
        switch self {
        case .sdnn: .sdnn
        case .restingHeartRate: .restingHeartRate
        case .heartRate: .heartRate
        case .sleep: .sleep
        }
    }
}
