import Foundation

/// Les réglages d'un exercice (spec M4 §5.3, issue #153) : incrément, échauffement, barre retenue, RPE et progression,
/// objectif à long terme. Un réglage nul suit la valeur par défaut.
public struct ExerciseSettings: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var exercise: ExerciseReference
    public var incrementKg: Double?
    public var warmupSetCount: Int?
    /// La barre choisie dans le calculateur de disques ; `nil` suit la barre devinée (`BarType.resolved`).
    public var barType: BarType?
    /// Faux : la séance ne demande pas le RPE de l'exercice et la progression l'ignore.
    public var rpeEnabled: Bool
    /// Faux : aucune hausse n'est proposée, les champs reprennent la dernière fois.
    public var progressionEnabled: Bool
    public var longTermGoal: LongTermGoal?
    /// Vrai : l'exercice est en favori, en tête de la bibliothèque et des choix d'exercice.
    public var isFavorite: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), exercise: ExerciseReference, incrementKg: Double? = nil, warmupSetCount: Int? = nil,
                barType: BarType? = nil, rpeEnabled: Bool = true, progressionEnabled: Bool = true,
                longTermGoal: LongTermGoal? = nil, isFavorite: Bool = false, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.exercise = exercise
        self.incrementKg = incrementKg
        self.warmupSetCount = warmupSetCount
        self.barType = barType
        self.rpeEnabled = rpeEnabled
        self.progressionEnabled = progressionEnabled
        self.longTermGoal = longTermGoal
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension ExerciseSettings {
    private enum CodingKeys: String, CodingKey {
        case id, exercise, incrementKg, warmupSetCount, barType, rpeEnabled, progressionEnabled, longTermGoal, isFavorite
        case createdAt, updatedAt
    }

    /// Un export d'avant les favoris n'a pas `isFavorite` : l'exercice se relit sans favori.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try container.decode(UUID.self, forKey: .id),
                  exercise: try container.decode(ExerciseReference.self, forKey: .exercise),
                  incrementKg: try container.decodeIfPresent(Double.self, forKey: .incrementKg),
                  warmupSetCount: try container.decodeIfPresent(Int.self, forKey: .warmupSetCount),
                  barType: try container.decodeIfPresent(BarType.self, forKey: .barType),
                  rpeEnabled: try container.decode(Bool.self, forKey: .rpeEnabled),
                  progressionEnabled: try container.decode(Bool.self, forKey: .progressionEnabled),
                  longTermGoal: try container.decodeIfPresent(LongTermGoal.self, forKey: .longTermGoal),
                  isFavorite: try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false,
                  createdAt: try container.decode(Date.self, forKey: .createdAt),
                  updatedAt: try container.decode(Date.self, forKey: .updatedAt))
    }
}

extension Sequence where Element == ExerciseSettings {
    /// Une ligne de réglages par exercice : la plus récente par `updatedAt` quand il y en a plusieurs (restauration iCloud),
    /// comme `ExerciseSettingsRepository.settings(for:)` et la fiche.
    public var latestByExercise: [ExerciseReference: ExerciseSettings] {
        Dictionary(map { ($0.exercise, $0) }, uniquingKeysWith: { lhs, rhs in rhs.updatedAt > lhs.updatedAt ? rhs : lhs })
    }

    /// Les exercices dont la ligne de réglages la plus récente coupe le RPE (Overload, `SPEC.md` §7.8).
    public var rpeDisabledExercises: Set<ExerciseReference> {
        Set(latestByExercise.values.filter { !$0.rpeEnabled }.map(\.exercise))
    }

    /// Les exercices dont la ligne de réglages la plus récente est en favori.
    public var favoriteExercises: Set<ExerciseReference> {
        Set(latestByExercise.values.filter(\.isFavorite).map(\.exercise))
    }
}
