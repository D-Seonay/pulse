/// L'objectif de sommeil : la durée visée chaque nuit, 8 h par défaut, de 6 h à 10 h par pas de 15 min.
/// Une nuit est courte quand elle reste plus d'une heure sous l'objectif.
public enum SleepGoal {
    public static let defaultMinutes = 480
    public static let range = 360...600
    public static let stepMinutes = 15
    public static let shortNightMarginMinutes = 60
    /// Sous 3 h endormies, la nuit est dite incomplète : presque toujours une montre posée une partie de la nuit (remise au
    /// poignet à l'aube, batterie vide), pas une nuit réellement si courte. Elle est alors traitée comme une nuit sans donnée :
    /// facteur sommeil absent, hors dette. Le seuil est la borne haute de la fourchette de l'issue #197 (2 à 3 h) : mieux vaut
    /// écarter une vraie nuit de 2 h 30, que la VFC et la FC de repos reflètent encore, que compter comme une nuit blanche les
    /// 2 h 30 enregistrées d'une nuit de 8 h.
    public static let minimumNightMinutes = 180

    /// L'objectif du profil ramené dans `range`, `defaultMinutes` sans profil ou sans valeur.
    public static func minutes(of profile: UserProfile?) -> Int {
        guard let minutes = profile?.sleepGoalMinutes else { return defaultMinutes }
        return min(max(minutes, range.lowerBound), range.upperBound)
    }

    /// Strictement plus d'une heure sous l'objectif : 7 h pile n'est pas une nuit courte à l'objectif par défaut.
    public static func isShortNight(asleepMinutes: Int, goalMinutes: Int) -> Bool {
        asleepMinutes < goalMinutes - shortNightMarginMinutes
    }

    /// Strictement moins de `minimumNightMinutes` endormies : 3 h pile comptent comme une nuit, courte.
    public static func isIncompleteNight(asleepMinutes: Int) -> Bool {
        asleepMinutes < minimumNightMinutes
    }
}
