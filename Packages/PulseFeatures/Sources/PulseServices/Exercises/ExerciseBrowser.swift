import Foundation
import PulseContent
import PulseDomain

/// Ce que rend une recherche dans la bibliothèque.
public struct ExerciseSearchOutcome: Sendable, Equatable {
    public var exercises: [ExerciseInfo]
    /// Vrai quand rien ne correspondait exactement et que les résultats rattrapent une faute de frappe.
    public var isApproximate: Bool

    public init(exercises: [ExerciseInfo], isApproximate: Bool = false) {
        self.exercises = exercises
        self.isApproximate = isApproximate
    }
}

/// Recherche, filtres et ordre de la bibliothèque d'exercices.
public enum ExerciseBrowser {
    /// Les exercices qui passent `filter` et répondent à `query` (voir `ExerciseSearch`). Avec une recherche, les plus pertinents
    /// d'abord ; à pertinence égale, comme sans recherche : les favoris, puis les récents dans l'ordre de `recent`, puis l'ordre
    /// alphabétique.
    public static func search(_ exercises: [ExerciseInfo], query: String, filter: ExerciseFilter = ExerciseFilter(),
                              recent: [ExerciseReference] = [], favorites: Set<ExerciseReference> = []) -> ExerciseSearchOutcome {
        let words = ExerciseSearch.words(query)
        let candidates = exercises.filter { filter.admits($0, isFavorite: favorites.contains($0.reference)) }
        var scored = score(candidates, words: words, fuzzy: false)
        var isApproximate = false
        if scored.isEmpty, !words.isEmpty {
            scored = score(candidates, words: words, fuzzy: true)
            isApproximate = !scored.isEmpty
        }
        let rank = Dictionary(recent.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let sorted = scored.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            let leftFavorite = favorites.contains(lhs.exercise.reference)
            if leftFavorite != favorites.contains(rhs.exercise.reference) { return leftFavorite }
            return switch (rank[lhs.exercise.reference], rank[rhs.exercise.reference]) {
            case (let left?, let right?): left < right
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): lhs.exercise.name.localizedStandardCompare(rhs.exercise.name) == .orderedAscending
            }
        }
        return ExerciseSearchOutcome(exercises: sorted.map(\.exercise), isApproximate: isApproximate)
    }

    /// Les exercices seuls de `search`.
    public static func results(_ exercises: [ExerciseInfo], query: String, filter: ExerciseFilter = ExerciseFilter(),
                               recent: [ExerciseReference] = [], favorites: Set<ExerciseReference> = []) -> [ExerciseInfo] {
        search(exercises, query: query, filter: filter, recent: recent, favorites: favorites).exercises
    }

    private static func score(_ exercises: [ExerciseInfo], words: [String], fuzzy: Bool) -> [(exercise: ExerciseInfo, score: Int)] {
        exercises.compactMap { exercise in
            ExerciseSearch.score(exercise, words: words, fuzzy: fuzzy).map { (exercise, $0) }
        }
    }
}
