import Foundation

/// L'équivalence charge ↔ répétitions de Marzagao (2026, préprint arXiv:2603.17495), reprise d'Overload (`SPEC.md` §7.10) :
/// M(w, r) = w × (1 + (r − 1)^0,85 / k(w)), avec k(w) = max(0,5 ; −2,55 + 4,58 × ln w), w en kilos.
///
/// Elle a été ajustée pour que deux séries d'une même personne (80 kg × 8 et 90 kg × 5) donnent le même résultat, et elle
/// rend compte d'un fait que Brzycki ou Epley ignorent : sur une charge légère, chaque répétition pèse plus. Elle ne sert
/// **qu'à comparer deux séries entre elles** (combien de répétitions après une hausse de charge) : elle n'a pas été validée sur
/// de vrais 1RM, et le 1RM affiché reste celui de Brzycki (`OneRepMax`).
public enum Marzagao {
    /// Au-delà de 30 répétitions, on sort du domaine où la formule a été ajustée.
    public static let maximumReps = 30
    private static let exponent = 0.85

    /// Le coefficient de la charge : jamais sous 0,5, pour que les très petites charges restent dans le domaine.
    static func coefficient(_ weightKg: Double) -> Double {
        max(0.5, -2.55 + 4.58 * log(weightKg))
    }

    /// La charge maximale équivalente à `weightKg` × `reps`.
    static func equivalentMax(weightKg: Double, reps: Int) -> Double {
        weightKg * (1 + pow(Double(reps - 1), exponent) / coefficient(weightKg))
    }

    /// Les répétitions à `newWeightKg` équivalentes à `weightKg` × `reps`, arrondies vers le bas : 80 kg × 12 → 10 à 82,5 kg ;
    /// 10 kg × 12 → 8 à 12 kg (Epley en donnerait 5). Au moins 1. `nil` sans charge, sans répétitions ou au-delà de
    /// `maximumReps`.
    public static func equivalentReps(from weightKg: Double, reps: Int, to newWeightKg: Double) -> Int? {
        guard weightKg > 0, newWeightKg > 0, (1...maximumReps).contains(reps) else { return nil }
        let excess = coefficient(newWeightKg) * (equivalentMax(weightKg: weightKg, reps: reps) / newWeightKg - 1)
        guard excess > 0 else { return 1 }
        return Int((1 + pow(excess, 1 / exponent) + 1e-9).rounded(.down))
    }
}
