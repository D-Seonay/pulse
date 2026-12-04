import PulseDesignSystem
import PulseDomain

/// La FC mesurée par la montre, écrite et dite : « FC moyenne 118 · max 162 », partagée par le récap et le détail d'une séance.
/// Les valeurs sont arrondies au battement ; une valeur absente (ou nulle) n'est pas écrite, et sans aucune valeur il n'y a pas
/// de ligne.
public enum HeartRateText {
    /// « FC moyenne 118 · max 162 », « FC moyenne 118 », « FC max 162 » ; `nil` sans valeur.
    public static func line(_ summary: WorkoutHeartRateSummary) -> String? {
        switch (beats(summary.average), beats(summary.max)) {
        case let (average?, max?):
            String(localized: "FC moyenne \(number(average)) · max \(number(max))", bundle: .module)
        case let (average?, nil):
            String(localized: "FC moyenne \(number(average))", bundle: .module)
        case let (nil, max?):
            String(localized: "FC max \(number(max))", bundle: .module)
        case (nil, nil):
            nil
        }
    }

    /// « Fréquence cardiaque moyenne 118 battements par minute, maximale 162 » ; l'unité suit la première valeur dite, au
    /// singulier jusqu'à 1 (« 1 battement par minute ») ; `nil` sans valeur.
    public static func spoken(_ summary: WorkoutHeartRateSummary) -> String? {
        switch (beats(summary.average), beats(summary.max)) {
        case let (average?, max?):
            String(localized: "Fréquence cardiaque moyenne \(count(average)), maximale \(number(max))", bundle: .module)
        case let (average?, nil):
            String(localized: "Fréquence cardiaque moyenne \(count(average))", bundle: .module)
        case let (nil, max?):
            String(localized: "Fréquence cardiaque maximale \(count(max))", bundle: .module)
        case (nil, nil):
            nil
        }
    }

    /// La valeur en battements entiers ; `nil` quand elle manque, n'est pas un nombre ou n'est pas positive.
    private static func beats(_ value: Double?) -> Int? {
        guard let value, value.isFinite, value >= 0.5, value < 1_000 else { return nil }
        return Int(value.rounded())
    }

    private static func number(_ beats: Int) -> String {
        PulseFormat.grouped(Double(beats), maxFractionDigits: 0)
    }

    private static func count(_ beats: Int) -> String {
        PulseSpoken.count(beats, singular: String(localized: "battement par minute", bundle: .module),
                          plural: String(localized: "battements par minute", bundle: .module))
    }
}
