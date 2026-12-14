import Foundation
import PulseContent
import PulseDomain

/// La recherche de la bibliothèque : le nom de l'exercice compte le plus, puis ses muscles principaux (« pecs », « ischios »,
/// « dos »), puis ses muscles secondaires, son matériel et son mouvement. Les accents, la casse et le pluriel ne comptent pas,
/// quelques abréviations courantes sont comprises (« dc », « sdt », « rdl ») et une faute de frappe est rattrapée quand rien ne
/// correspond exactement.
enum ExerciseSearch {
    /// Les mots repliés de la requête, au singulier, sans les petits mots, abréviations développées.
    static func words(_ query: String) -> [String] {
        let raw = SearchText.fold(query).split(separator: " ").map(String.init)
        let meaningful = raw.filter { !stopWords.contains($0) }
        return (meaningful.isEmpty ? raw : meaningful).flatMap { abbreviations[$0] ?? [singular($0)] }
    }

    /// La pertinence de l'exercice pour ces mots ; `nil` quand un mot ne correspond à rien. `fuzzy` accepte une faute de frappe
    /// (une lettre de trop, de moins ou inversée ; deux pour un mot de 7 lettres et plus).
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

    /// Le singulier approximatif d'un mot replié : « fessiers » → « fessier », « abdominaux » → « abdominau ». Appliqué aux deux
    /// côtés de la comparaison, il suffit à confondre singulier et pluriel.
    static func singular(_ word: String) -> String {
        guard word.count > 3, let last = word.last, last == "s" || last == "x" else { return word }
        return String(word.dropLast())
    }

    /// Les mots repliés et au singulier d'un texte.
    static func tokens(_ text: String) -> [String] {
        SearchText.fold(text).split(separator: " ").map { singular(String($0)) }
    }

    /// La distance de Damerau-Levenshtein restreinte, arrêtée dès qu'elle dépasse `limit`.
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

    // MARK: - Champs

    /// Ce que la recherche lit d'un exercice, déjà replié. Le nom affiché compte le plus ; l'autre nom (l'anglais dans l'app en
    /// français, le français dans l'app en anglais) sert d'alias et compte peu, pour que « pecs » ne remonte pas l'oiseau
    /// (« Reverse Pec Deck ») avant les exercices de pectoraux.
    private struct Fields {
        /// Le nom affiché, replié (pour « contient » et le bonus de début de nom).
        let names: [String]
        let nameTokens: Set<String>
        let aliasNames: [String]
        let aliasTokens: Set<String>
        /// Le premier muscle principal, celui qui définit l'exercice.
        let mainMuscle: Set<String>
        /// Les autres muscles principaux et leur groupe.
        let primary: Set<String>
        /// Muscles secondaires, matériel et mouvement.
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

        /// Une faute de frappe : 2 quand le mot entier est proche d'un mot connu, 1 quand il est proche du début d'un mot
        /// (mot tapé à moitié, à partir de 5 lettres), 0 sinon.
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

    // MARK: - Vocabulaire

    private static let stopWords: Set<String> = ["a", "au", "aux", "d", "de", "des", "du", "en", "l", "la", "le", "les", "the",
                                                 "with", "et", "and", "avec"]

    /// Abréviations de salle développées en mots du nom.
    private static let abbreviations: [String: [String]] = [
        "dc": ["developpe", "couche"], "di": ["developpe", "incline"], "dm": ["developpe", "militaire"],
        "sdt": ["souleve", "terre"], "rdl": ["roumain"], "ohp": ["overhead", "press"], "bss": ["bulgare"]
    ]

    /// Les mots qui désignent un muscle, en français et en anglais, plus son nom et celui de son groupe dans la langue de l'app.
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

    /// Les mots qui désignent un matériel, en français et en anglais, plus son nom dans la langue de l'app.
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
