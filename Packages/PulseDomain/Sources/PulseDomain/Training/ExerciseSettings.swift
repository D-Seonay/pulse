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
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), exercise: ExerciseReference, incrementKg: Double? = nil, warmupSetCount: Int? = nil,
                barType: BarType? = nil, rpeEnabled: Bool = true, progressionEnabled: Bool = true,
                longTermGoal: LongTermGoal? = nil, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.exercise = exercise
        self.incrementKg = incrementKg
        self.warmupSetCount = warmupSetCount
        self.barType = barType
        self.rpeEnabled = rpeEnabled
        self.progressionEnabled = progressionEnabled
        self.longTermGoal = longTermGoal
        self.createdAt = createdAt
        self.updatedAt = updatedAt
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
}
