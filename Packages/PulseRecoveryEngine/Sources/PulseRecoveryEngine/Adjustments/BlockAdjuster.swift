import PulseDomain

/// La consigne d'une semaine de bloc (#247), par-dessus la progression séance par séance. L'accumulation n'ajoute rien ; la
/// décharge prévue est celle de `DeloadAdjuster`. Reste l'intensification : le RPE visé de chaque exercice monte de 0,5, sans
/// dépasser 9 ; les séries, les répétitions et les repos ne changent pas.
public enum BlockAdjuster {
    public static let intensificationRPEIncrease = 0.5
    /// Le plafond du RPE relevé : un RPE visé déjà au-dessus ne baisse pas.
    public static let intensificationRPECeiling = 9.0

    /// L'ajustement nommé que porte une séance de la semaine d'intensification.
    public static var intensificationAdjustment: SessionAdjustment {
        SessionAdjustment(kind: .blockIntensification,
                          reason: String(localized: "Semaine d'intensification : RPE visé + 0,5", bundle: .module),
                          value: intensificationRPEIncrease)
    }

    /// Relève le RPE visé d'un jour de musculation ; un jour de course, ou un jour dont aucun RPE ne peut monter, reste tel quel,
    /// sans ajustement.
    public static func intensify(_ day: RoutineDay) -> AdjustedSession {
        guard day.kind == .strength else { return AdjustedSession(day: day) }
        var adjusted = day
        adjusted.exercises = day.exercises.map { exercise in
            var copy = exercise
            copy.targetRPE = intensified(exercise.targetRPE)
            return copy
        }
        guard adjusted.exercises != day.exercises else { return AdjustedSession(day: day) }
        return AdjustedSession(day: adjusted, adjustments: [intensificationAdjustment])
    }

    /// RPE + 0,5, plafonné à 9 ; un RPE déjà à 9 ou plus reste le même.
    static func intensified(_ rpe: Double) -> Double {
        rpe >= intensificationRPECeiling ? rpe : min(rpe + intensificationRPEIncrease, intensificationRPECeiling)
    }
}
