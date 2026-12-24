import Foundation
import PulseContent
import PulseDomain

/// The library search: the exercise name counts the most, then its primary muscles (« pecs », « ischios »,
/// « dos »), then its secondary muscles, its equipment and its movement. Accents, case and plurals do not count,
/// a few common abbreviations are understood (« dc », « sdt », « rdl ») and a typo is caught when nothing
/// matches exactly.
enum ExerciseSearch {
    /// The folded words of the query, singular, without small words, abbreviations expanded.
    static func words(_ query: String) -> [String] {
        let raw = SearchText.fold(query).split(separator: " ").map(String.init)
        let meaningful = raw.filter { !stopWords.contains($0) }
        return (meaningful.isEmpty ? raw : meaningful).flatMap { abbreviations[$0] ?? [singular($0)] }
    }

    /// The relevance of the exercise for these words; `nil` when a word matches nothing. `fuzzy` accepts a typo
    /// (one letter too many, too few or swapped; two for a word of 7 letters or more).
    static func score(_ exercise: ExerciseInfo, words: [String], fuzzy: Bool) -> Int? {
        guard !words.isEmpty else { return 0 }
        let fields = Fields(exercise)
        var total = 0
        for word in words {
            let points = fields.points(for: word, fuzzy: fuzzy)
            guard points > 0 else { return nil }
            total += points
        }
        let phrase = words.joined(separator: " ")
        if fields.names.contains(where: { $0.hasPrefix(phrase) }) { total += 5 }
        return total
    }

    /// The approximate singular of a folded word: « fessiers » → « fessier », « abdominaux » → « abdominau ». Applied to both
    /// sides of the comparison, it is enough to confuse singular and plural.
    static func singular(_ word: String) -> String {
        guard word.count > 3, let last = word.last, last == "s" || last == "x" else { return word }
        return String(word.dropLast())
    }

    /// The folded, singular words of a text.
    static func tokens(_ text: String) -> [String] {
        SearchText.fold(text).split(separator: " ").map { singular(String($0)) }
    }

    /// The restricted Damerau-Levenshtein distance, stopped as soon as it exceeds `limit`.
    static func distance(_ lhs: String, _ rhs: String, limit: Int) -> Int {
        let left = Array(lhs), right = Array(rhs)
        guard abs(left.count - right.count) <= limit else { return limit + 1 }
        if left.isEmpty || right.isEmpty { return max(left.count, right.count) }
        var previous2 = [Int](repeating: 0, count: right.count + 1)
        var previous = Array(0...right.count)
        var current = [Int](repeating: 0, count: right.count + 1)
        for row in 1...left.count {
            current[0] = row
            var rowMinimum = current[0]
            for column in 1...right.count {
                let cost = left[row - 1] == right[column - 1] ? 0 : 1
                current[column] = min(previous[column] + 1, current[column - 1] + 1, previous[column - 1] + cost)
                if row > 1, column > 1, left[row - 1] == right[column - 2], left[row - 2] == right[column - 1] {
                    current[column] = min(current[column], previous2[column - 2] + 1)
                }
                rowMinimum = min(rowMinimum, current[column])
            }
            if rowMinimum > limit { return limit + 1 }
            (previous2, previous, current) = (previous, current, previous2)
        }
        return previous[right.count]
    }

    // MARK: - Fields

    /// What the search reads from an exercise, already folded. The displayed name counts the most; the other name (English in the
    /// French app, French in the English app) serves as an alias and counts little, so that « pecs » does not bring up the bird
    /// (« Reverse Pec Deck ») before the chest exercises.
    private struct Fields {
        /// The displayed name, folded (for « contient » and the start-of-name bonus).
        let names: [String]
        let nameTokens: Set<String>
        let aliasNames: [String]
        let aliasTokens: Set<String>
        /// The first primary muscle, the one that defines the exercise.
        let mainMuscle: Set<String>
        /// The other primary muscles and their group.
        let primary: Set<String>
        /// Secondary muscles, equipment and movement.
        let secondary: Set<String>

        init(_ exercise: ExerciseInfo) {
            let shown = SearchText.fold(exercise.name)
            names = [shown]
            nameTokens = Set(ExerciseSearch.tokens(shown))
            aliasNames = [exercise.englishName, exercise.content?.name.fr].compactMap { $0 }.map(SearchText.fold)
                .filter { $0 != shown }
            aliasTokens = Set(aliasNames.flatMap(ExerciseSearch.tokens))
            mainMuscle = Set(exercise.primaryMuscles.prefix(1).flatMap(ExerciseSearch.keywords(for:)))
            primary = Set(exercise.primaryMuscles.dropFirst().flatMap(ExerciseSearch.keywords(for:)))
            secondary = Set(exercise.secondaryMuscles.flatMap(ExerciseSearch.keywords(for:))
                + ExerciseSearch.keywords(for: exercise.equipment)
                + ExerciseSearch.tokens(exercise.pattern.localizedName))
        }

        func points(for word: String, fuzzy: Bool) -> Int {
            if nameTokens.contains(word) { return 8 }
            if nameTokens.contains(where: { $0.hasPrefix(word) }) { return 7 }
            if names.contains(where: { $0.contains(word) }) { return 5 }
            if mainMuscle.contains(where: { $0.hasPrefix(word) }) { return 4 }
            if primary.contains(where: { $0.hasPrefix(word) }) { return 3 }
            if aliasTokens.contains(where: { $0.hasPrefix(word) }) || aliasNames.contains(where: { $0.contains(word) }) { return 2 }
            if secondary.contains(where: { $0.hasPrefix(word) }) { return 2 }
            return fuzzy ? fuzzyPoints(for: word) : 0
        }

        /// A typo: 2 when the whole word is close to a known word, 1 when it is close to the start of a word
        /// (half-typed word, from 5 letters), 0 otherwise.
        private func fuzzyPoints(for word: String) -> Int {
            guard word.count >= 4 else { return 0 }
            let limit = word.count >= 7 ? 2 : 1
            let known = nameTokens.union(mainMuscle).union(primary).union(secondary).filter { $0.count >= 3 }
            if known.contains(where: { ExerciseSearch.distance(word, $0, limit: limit) <= limit }) { return 2 }
            guard word.count >= 5 else { return 0 }
            let halfTyped = known.contains { token in
                (word.count - 1...word.count + 1).filter { $0 < token.count }.contains {
                    ExerciseSearch.distance(word, String(token.prefix($0)), limit: limit) <= limit
                }
            }
            return halfTyped ? 1 : 0
        }
    }

    // MARK: - Vocabulary

    private static let stopWords: Set<String> = ["a", "au", "aux", "d", "de", "des", "du", "en", "l", "la", "le", "les", "the",
                                                 "with", "et", "and", "avec"]

    /// Gym abbreviations expanded into words of the name.
    private static let abbreviations: [String: [String]] = [
        "dc": ["developpe", "couche"], "di": ["developpe", "incline"], "dm": ["developpe", "militaire"],
        "sdt": ["souleve", "terre"], "rdl": ["roumain"], "ohp": ["overhead", "press"], "bss": ["bulgare"]
    ]

    /// The words that name a muscle, in French and English, plus its name and that of its group in the app language.
    static func keywords(for muscle: Muscle) -> [String] {
        tokens(muscleWords[muscle] ?? "") + tokens(muscle.localizedName) + tokens(MuscleGroup(muscle).localizedName)
    }

    private static let muscleWords: [Muscle: String] = [
        .chest: "pectoraux pecs poitrine chest pectoral",
        .frontDelts: "epaules deltoides delts anterieurs shoulders front",
        .sideDelts: "epaules deltoides delts lateraux shoulders side",
        .rearDelts: "epaules deltoides delts posterieurs arriere shoulders rear",
        .traps: "trapezes traps",
        .lats: "dos dorsaux grand dorsal lats back",
        .upperBack: "dos rhomboides haut back upper",
        .lowerBack: "dos lombaires bas back lower",
        .biceps: "biceps bras arms",
        .triceps: "triceps bras arms",
        .forearms: "avant bras forearms poignets grip wrists",
        .abs: "abdos abdominaux ventre abs core gainage",
        .obliques: "obliques abdos core",
        .quads: "quadriceps quadri quads cuisses jambes legs",
        .hamstrings: "ischios ischio jambiers hamstrings cuisses jambes legs",
        .glutes: "fessiers fesses glutes jambes legs",
        .adductors: "adducteurs adductors",
        .abductors: "abducteurs abductors hanches hips moyen",
        .calves: "mollets calves calf",
        .hipFlexors: "psoas flechisseurs hanches hip flexors"
    ]

    /// The words that name a piece of equipment, in French and English, plus its name in the app language.
    static func keywords(for equipment: Equipment) -> [String] {
        let words: String = switch equipment {
        case .barbell: "barre barbell"
        case .ezBar: "barre ez bar"
        case .dumbbell: "halteres dumbbells db"
        case .kettlebell: "kettlebell kb"
        case .medicineBall: "medecine ball medicine balle lestee"
        case .machine: "machine"
        case .cable: "poulie cable"
        case .smithMachine: "smith guidee"
        case .band: "elastique band"
        case .bodyweight: "poids du corps pdc sans materiel bodyweight calisthenics"
        }
        return tokens(words) + tokens(equipment.localizedName)
    }
}
