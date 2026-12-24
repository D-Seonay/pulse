import Foundation

/// The settings of an exercise (M4 spec §5.3, issue #153): increment, warm-up, chosen bar, RPE and progression, long-term
/// goal. A nil setting follows the default value.
public struct ExerciseSettings: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    public var exercise: ExerciseReference
    public var incrementKg: Double?
    public var warmupSetCount: Int?
    /// The bar chosen in the plate calculator; `nil` follows the guessed bar (`BarType.resolved`).
    public var barType: BarType?
    /// False: the session does not ask for the RPE of the exercise and progression ignores it.
    public var rpeEnabled: Bool
    /// False: no increase is suggested, the fields repeat the last time.
    public var progressionEnabled: Bool
    public var longTermGoal: LongTermGoal?
    /// True: the exercise is a favorite, at the top of the library and of the exercise pickers.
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

    /// An export from before favorites has no `isFavorite`: the exercise reads back without favorite.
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
    /// One settings row per exercise: the most recent by `updatedAt` when there are several (iCloud restore), like
    /// `ExerciseSettingsRepository.settings(for:)` and the detail screen.
    public var latestByExercise: [ExerciseReference: ExerciseSettings] {
        Dictionary(map { ($0.exercise, $0) }, uniquingKeysWith: { lhs, rhs in rhs.updatedAt > lhs.updatedAt ? rhs : lhs })
    }

    /// The exercises whose most recent settings row turns RPE off (Overload, `SPEC.md` §7.8).
    public var rpeDisabledExercises: Set<ExerciseReference> {
        Set(latestByExercise.values.filter { !$0.rpeEnabled }.map(\.exercise))
    }

    /// The exercises whose most recent settings row is a favorite.
    public var favoriteExercises: Set<ExerciseReference> {
        Set(latestByExercise.values.filter(\.isFavorite).map(\.exercise))
    }
}
