/// Le score de récupération est un nombre entier de 0 à 100 (#202).
///
/// Il est arrondi une seule fois, dans le moteur, avant que la catégorie ne se calcule : l'écran affichait « 65 » pour un score
/// de 64,6 rangé en fatigue modérée (séance allégée), et « 90 » pour un 89,5 rangé en normal. Le score mesuré
/// (`RecoveryCalculator.weightedScore`), le score estimé du check-in (`CheckInScorer`) et le ressenti (`FeelingAdjustment`)
/// passent tous par ici ; plus rien, en aval, ne voit de décimales. Les sous-scores des facteurs gardent les leurs.
public enum RecoveryScore {
    /// L'arrondi au plus proche, la demie vers le haut (64,5 donne 65, comme à l'affichage), borné à 0…100.
    public static func rounded(_ raw: Double) -> Double {
        min(100, max(0, raw.rounded()))
    }
}
