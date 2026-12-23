import Foundation
import PulseContent
import PulseDomain

/// What a library search returns.
public struct ExerciseSearchOutcome: Sendable, Equatable {
    public var exercises: [ExerciseInfo]
    /// True when nothing matched exactly and the results make up for a typo.
    public var isApproximate: Bool

    public init(exercises: [ExerciseInfo], isApproximate: Bool = false) {
        self.exercises = exercises
        self.isApproximate = isApproximate
    }
}

/// Search, filters and order of the exercise library.
public enum ExerciseBrowser {
    /// The exercises that pass `filter` and match `query` (see `ExerciseSearch`). With a search, the most relevant first; at
    /// equal relevance, as without a search: favorites, then recents in the order of `recent`, then alphabetical order.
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

    /// Only the exercises of `search`.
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
