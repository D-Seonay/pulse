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

/// Anti-interference rules of the V1 spec §6.5, each one can be turned off.
public enum AntiInterferenceRule: String, Sendable, Codable, CaseIterable {
    case noIntenseRunAfterHeavyLegs
    case sameDayOrdering
    case fullRestDay
}

public enum Theme: String, Sendable, Codable, CaseIterable {
    case amber
    case amethyst
}

/// The app's appearance (issue #185): the system's, or forced to light or dark. Light paper remains the one for profiles
/// from before this setting. The live session and its recap stay black whatever the choice.
public enum Appearance: String, Sendable, Codable, CaseIterable {
    case system
    case light
    case dark
}

/// The user's profile, a single record (spec M2 §5.3). `focus`: 0 = strength, 1 = endurance.
public struct UserProfile: Sendable, Equatable, Codable, Identifiable {
    public var id: UUID
    /// First name entered at the welcome screen, used for greetings. Nil until it is filled in.
    public var firstName: String?
    public var sex: Sex
    public var birthDate: Date?
    public var heightCm: Double?
    public var weightKg: Double?
    /// The target weight, in kilograms; nil until a goal is chosen. Shown on the chart and the Weight card.
    public var targetWeightKg: Double?
    public var strengthLevel: TrainingLevel
    public var runningLevel: TrainingLevel
    /// Strength training experience, optional (issue #150); nil until it is filled in.
    public var trainingAge: TrainingAge?
    /// When the experience was filled in: the start of training is counted from it.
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
    /// The weight of the Olympic bar, the default bar.
    public var barWeightKg: Double
    public var womenBarWeightKg: Double
    public var ezBarWeightKg: Double
    public var trapBarWeightKg: Double
    public var availablePlatesKg: [Double]
    public var defaultRestSeconds: Int
    public var autoWarmupEnabled: Bool
    public var theme: Theme
    /// Light, dark or the system's; light by default, like the app before this setting.
    public var appearance: Appearance
    public var morningScoreNotification: Bool
    public var morningScoreDeadlineMinutes: Int?
    public var supplementRemindersEnabled: Bool
    public var restTimerNotificationEnabled: Bool
    /// Target sleep duration, in minutes. Nil until chosen: `SleepGoal.minutes(of:)` then targets 8 h.
    public var sleepGoalMinutes: Int?
    /// Weekday wake-up time, in minutes after midnight. Nil until it is filled in.
    public var weekdayWakeMinutes: Int?
    /// Weekend wake-up time, in minutes after midnight. Nil until it is filled in.
    public var weekendWakeMinutes: Int?
    /// Bedtime reminder, off by default.
    public var bedtimeReminderEnabled: Bool
    /// How far ahead of bedtime the reminder fires, in minutes. Nil until chosen.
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
    /// Turns an anti-interference rule on or off. Disabled rules stay in the order of `AntiInterferenceRule.allCases`,
    /// without duplicates: the program editor and Settings write the same list.
    public mutating func setRule(_ rule: AntiInterferenceRule, enabled: Bool) {
        var disabled = antiInterferenceRulesDisabled.filter { $0 != rule }
        if !enabled { disabled.append(rule) }
        antiInterferenceRulesDisabled = AntiInterferenceRule.allCases.filter(disabled.contains)
    }

    /// The weight of a bar, in kilograms.
    public func barWeightKg(for bar: BarType) -> Double {
        switch bar {
        case .olympic: barWeightKg
        case .women: womenBarWeightKg
        case .ez: ezBarWeightKg
        case .trap: trapBarWeightKg
        }
    }

    /// Sets the weight of a bar.
    public mutating func setBarWeightKg(_ kilograms: Double, for bar: BarType) {
        switch bar {
        case .olympic: barWeightKg = kilograms
        case .women: womenBarWeightKg = kilograms
        case .ez: ezBarWeightKg = kilograms
        case .trap: trapBarWeightKg = kilograms
        }
    }

    /// Sets the experience, records when, and derives the strength level from it; `nil` clears it with its date and keeps
    /// the level, that of a profile that never had experience.
    public mutating func setTrainingAge(_ age: TrainingAge?, at date: Date) {
        trainingAge = age
        trainingAgeSetAt = age == nil ? nil : date
        if let age { strengthLevel = age.strengthLevel }
    }
}
