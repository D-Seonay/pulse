import Foundation

public enum Sex: String, Sendable, Codable, CaseIterable {
    case female
    case male
    case unspecified
}

public enum TrainingLevel: String, Sendable, Codable, CaseIterable {
    case beginner
    case intermediate
    case advanced
}

public enum Weekday: String, Sendable, Codable, CaseIterable {
    case monday
    case tuesday
    case wednesday
    case thursday
    case friday
    case saturday
    case sunday
}

public enum EquipmentAccess: String, Sendable, Codable, CaseIterable {
    case fullGym
    case homeGym
    case bodyweight
}

public enum PainArea: String, Sendable, Codable, CaseIterable {
    case shoulders
    case lowerBack
    case knees
    case wrists
}

public enum WeightUnit: String, Sendable, Codable, CaseIterable {
    case kg
    case lb
}

/// Règles anti-interférence de la spec V1 §6.5, chacune désactivable.
public enum AntiInterferenceRule: String, Sendable, Codable, CaseIterable {
    case noIntenseRunAfterHeavyLegs
    case sameDayOrdering
    case fullRestDay
}

public enum Theme: String, Sendable, Codable, CaseIterable {
    case amber
    case amethyst
}

/// L'apparence de l'app (issue #185) : celle du système, ou forcée en clair ou en sombre. Le papier clair reste celui des profils
/// d'avant ce réglage. La séance en direct et son récap restent noirs quel que soit le choix.
public enum Appearance: String, Sendable, Codable, CaseIterable {
    case system
    case light
    case dark
}

/// Le profil de l'utilisateur, un seul enregistrement (spec M2 §5.3). `focus` : 0 = force, 1 = endurance.
public struct UserProfile: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    /// Prénom saisi à l'accueil, utilisé pour les salutations. Nul tant qu'il n'est pas renseigné.
    public var firstName: String?
    public var sex: Sex
    public var birthDate: Date?
    public var heightCm: Double?
    public var weightKg: Double?
    /// Le poids visé, en kilos ; nul tant qu'aucun objectif n'est choisi. Montré sur la courbe et la carte Poids.
    public var targetWeightKg: Double?
    public var strengthLevel: TrainingLevel
    public var runningLevel: TrainingLevel
    /// L'ancienneté en musculation, facultative (issue #150) ; nulle tant qu'elle n'est pas renseignée.
    public var trainingAge: TrainingAge?
    /// Le moment où l'ancienneté a été renseignée : le début de l'entraînement se compte depuis lui.
    public var trainingAgeSetAt: Date?
    public var focus: Double
    public var trainingDaysPerWeek: Int
    public var restWeekdays: [Weekday]
    public var equipmentAccess: EquipmentAccess
    public var painAreas: [PainArea]
    public var weightUnit: WeightUnit
    public var adaptationEnabled: Bool
    public var antiInterferenceRulesDisabled: [AntiInterferenceRule]
    public var upperIncrementKg: Double
    public var lowerIncrementKg: Double
    /// Le poids de la barre olympique, la barre par défaut.
    public var barWeightKg: Double
    public var womenBarWeightKg: Double
    public var ezBarWeightKg: Double
    public var trapBarWeightKg: Double
    public var availablePlatesKg: [Double]
    public var defaultRestSeconds: Int
    public var autoWarmupEnabled: Bool
    public var theme: Theme
    /// Clair, sombre ou celui du système ; clair par défaut, comme l'app avant ce réglage.
    public var appearance: Appearance
    public var morningScoreNotification: Bool
    public var morningScoreDeadlineMinutes: Int?
    public var supplementRemindersEnabled: Bool
    public var restTimerNotificationEnabled: Bool
    /// Durée de sommeil visée, en minutes. Nulle tant qu'elle n'est pas choisie : `SleepGoal.minutes(of:)` vise alors 8 h.
    public var sleepGoalMinutes: Int?
    /// Heure de lever en semaine, en minutes après minuit. Nulle tant qu'elle n'est pas renseignée.
    public var weekdayWakeMinutes: Int?
    /// Heure de lever le week-end, en minutes après minuit. Nulle tant qu'elle n'est pas renseignée.
    public var weekendWakeMinutes: Int?
    /// Rappel de coucher, coupé par défaut.
    public var bedtimeReminderEnabled: Bool
    /// Avance du rappel sur l'heure de coucher, en minutes. Nulle tant qu'elle n'est pas choisie.
    public var bedtimeReminderLeadMinutes: Int?
    public var onboardingCompletedAt: Date?
    public var activeProgramID: UUID?
    public var deloadWeekStartedAt: Date?
    public var deloadDeclinedAt: Date?
    /// The breaks from training (holidays, illness, personal reasons), past, running and upcoming, sorted by first day.
    public var trainingBreaks: [TrainingBreak]
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        firstName: String? = nil,
        sex: Sex = .unspecified,
        birthDate: Date? = nil,
        heightCm: Double? = nil,
        weightKg: Double? = nil,
        targetWeightKg: Double? = nil,
        strengthLevel: TrainingLevel = .beginner,
        runningLevel: TrainingLevel = .beginner,
        trainingAge: TrainingAge? = nil,
        trainingAgeSetAt: Date? = nil,
        focus: Double = 0.5,
        trainingDaysPerWeek: Int = 3,
        restWeekdays: [Weekday] = [],
        equipmentAccess: EquipmentAccess = .fullGym,
        painAreas: [PainArea] = [],
        weightUnit: WeightUnit = .kg,
        adaptationEnabled: Bool = true,
        antiInterferenceRulesDisabled: [AntiInterferenceRule] = [],
        upperIncrementKg: Double = 2.5,
        lowerIncrementKg: Double = 5,
        barWeightKg: Double = 20,
        womenBarWeightKg: Double = 15,
        ezBarWeightKg: Double = 10,
        trapBarWeightKg: Double = 25,
        availablePlatesKg: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25],
        defaultRestSeconds: Int = 90,
        autoWarmupEnabled: Bool = true,
        theme: Theme = .amber,
        appearance: Appearance = .light,
        morningScoreNotification: Bool = true,
        morningScoreDeadlineMinutes: Int? = nil,
        supplementRemindersEnabled: Bool = true,
        restTimerNotificationEnabled: Bool = true,
        sleepGoalMinutes: Int? = nil,
        weekdayWakeMinutes: Int? = nil,
        weekendWakeMinutes: Int? = nil,
        bedtimeReminderEnabled: Bool = false,
        bedtimeReminderLeadMinutes: Int? = nil,
        onboardingCompletedAt: Date? = nil,
        activeProgramID: UUID? = nil,
        deloadWeekStartedAt: Date? = nil,
        deloadDeclinedAt: Date? = nil,
        trainingBreaks: [TrainingBreak] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.firstName = firstName
        self.sex = sex
        self.birthDate = birthDate
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.targetWeightKg = targetWeightKg
        self.strengthLevel = strengthLevel
        self.runningLevel = runningLevel
        self.trainingAge = trainingAge
        self.trainingAgeSetAt = trainingAgeSetAt
        self.focus = focus
        self.trainingDaysPerWeek = trainingDaysPerWeek
        self.restWeekdays = restWeekdays
        self.equipmentAccess = equipmentAccess
        self.painAreas = painAreas
        self.weightUnit = weightUnit
        self.adaptationEnabled = adaptationEnabled
        self.antiInterferenceRulesDisabled = antiInterferenceRulesDisabled
        self.upperIncrementKg = upperIncrementKg
        self.lowerIncrementKg = lowerIncrementKg
        self.barWeightKg = barWeightKg
        self.womenBarWeightKg = womenBarWeightKg
        self.ezBarWeightKg = ezBarWeightKg
        self.trapBarWeightKg = trapBarWeightKg
        self.availablePlatesKg = availablePlatesKg
        self.defaultRestSeconds = defaultRestSeconds
        self.autoWarmupEnabled = autoWarmupEnabled
        self.theme = theme
        self.appearance = appearance
        self.morningScoreNotification = morningScoreNotification
        self.morningScoreDeadlineMinutes = morningScoreDeadlineMinutes
        self.supplementRemindersEnabled = supplementRemindersEnabled
        self.restTimerNotificationEnabled = restTimerNotificationEnabled
        self.sleepGoalMinutes = sleepGoalMinutes
        self.weekdayWakeMinutes = weekdayWakeMinutes
        self.weekendWakeMinutes = weekendWakeMinutes
        self.bedtimeReminderEnabled = bedtimeReminderEnabled
        self.bedtimeReminderLeadMinutes = bedtimeReminderLeadMinutes
        self.onboardingCompletedAt = onboardingCompletedAt
        self.activeProgramID = activeProgramID
        self.deloadWeekStartedAt = deloadWeekStartedAt
        self.deloadDeclinedAt = deloadDeclinedAt
        self.trainingBreaks = trainingBreaks
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension UserProfile {
    /// Active ou coupe une règle anti-interférence. Les règles coupées restent dans l'ordre de `AntiInterferenceRule.allCases`,
    /// sans doublon : l'éditeur de programme et les Paramètres écrivent la même liste.
    public mutating func setRule(_ rule: AntiInterferenceRule, enabled: Bool) {
        var disabled = antiInterferenceRulesDisabled.filter { $0 != rule }
        if !enabled { disabled.append(rule) }
        antiInterferenceRulesDisabled = AntiInterferenceRule.allCases.filter(disabled.contains)
    }

    /// Le poids d'une barre, en kilos.
    public func barWeightKg(for bar: BarType) -> Double {
        switch bar {
        case .olympic: barWeightKg
        case .women: womenBarWeightKg
        case .ez: ezBarWeightKg
        case .trap: trapBarWeightKg
        }
    }

    /// Règle le poids d'une barre.
    public mutating func setBarWeightKg(_ kilograms: Double, for bar: BarType) {
        switch bar {
        case .olympic: barWeightKg = kilograms
        case .women: womenBarWeightKg = kilograms
        case .ez: ezBarWeightKg = kilograms
        case .trap: trapBarWeightKg = kilograms
        }
    }

    /// Renseigne l'ancienneté, note quand, et en déduit le niveau en musculation ; `nil` l'efface avec sa date et garde le
    /// niveau, celui d'un profil qui n'a jamais eu d'ancienneté.
    public mutating func setTrainingAge(_ age: TrainingAge?, at date: Date) {
        trainingAge = age
        trainingAgeSetAt = age == nil ? nil : date
        if let age { strengthLevel = age.strengthLevel }
    }
}
