import Foundation
import PulseDomain
import SwiftData

@Model
public final class StoredProfile {
    public var id: UUID = UUID()
    public var firstName: String?
    public var sex: String = Sex.unspecified.rawValue
    public var birthDate: Date?
    public var heightCm: Double?
    public var weightKg: Double?
    /// Added in V16: an older profile reads back without a weight target.
    public var targetWeightKg: Double?
    public var strengthLevel: String = TrainingLevel.beginner.rawValue
    public var runningLevel: String = TrainingLevel.beginner.rawValue
    public var focus: Double = 0.5
    public var trainingDaysPerWeek: Int = 3
    public var restWeekdays: Data?
    public var equipmentAccess: String = EquipmentAccess.fullGym.rawValue
    public var painAreas: Data?
    public var weightUnit: String = WeightUnit.kg.rawValue
    public var adaptationEnabled: Bool = true
    public var antiInterferenceRulesDisabled: Data?
    public var upperIncrementKg: Double = 2.5
    public var lowerIncrementKg: Double = 5
    public var barWeightKg: Double = 20
    public var availablePlatesKg: Data?
    public var womenBarWeightKg: Double = 15
    public var ezBarWeightKg: Double = 10
    public var trapBarWeightKg: Double = 25
    public var trainingAge: String?
    public var trainingAgeSetAt: Date?
    public var defaultRestSeconds: Int = 90
    public var autoWarmupEnabled: Bool = true
    public var theme: String = Theme.amber.rawValue
    /// Added in V13: an older profile reads back as light.
    public var appearance: String = Appearance.light.rawValue
    public var morningScoreNotification: Bool = true
    public var morningScoreDeadlineMinutes: Int?
    public var supplementRemindersEnabled: Bool = true
    public var restTimerNotificationEnabled: Bool = true
    public var sleepGoalMinutes: Int?
    public var weekdayWakeMinutes: Int?
    public var weekendWakeMinutes: Int?
    public var bedtimeReminderEnabled: Bool = false
    public var bedtimeReminderLeadMinutes: Int?
    public var onboardingCompletedAt: Date?
    public var activeProgramID: UUID?
    public var deloadWeekStartedAt: Date?
    public var deloadDeclinedAt: Date?
    /// Added in V21: a profile from before reads back without any training break.
    public var trainingBreaks: Data?
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var deletedAt: Date?

    public init(_ profile: UserProfile) {
        id = profile.id
        createdAt = profile.createdAt
        applyPlainColumns(profile)
        applyDecodedColumns(profile, replacing: nil)
    }

    /// Copies all fields except `id` and `createdAt`. A column read back by decoding (enumeration as text, JSON list) is
    /// rewritten only if its domain value changed: a value written by a newer version, unreadable here and read back
    /// through its fallback, stays as it is instead of being erased on all devices (#215).
    public func apply(_ profile: UserProfile) {
        let current = toDomain()
        applyPlainColumns(profile)
        applyDecodedColumns(profile, replacing: current)
    }

    /// The columns read back by decoding. `current` is the profile read before the write; `nil` for a new row, which
    /// writes them all.
    private func applyDecodedColumns(_ profile: UserProfile, replacing current: UserProfile?) {
        applyEnumColumns(profile, replacing: current)
        if profile.restWeekdays != current?.restWeekdays { restWeekdays = CodableColumn.encode(profile.restWeekdays) }
        if profile.painAreas != current?.painAreas { painAreas = CodableColumn.encode(profile.painAreas) }
        if profile.antiInterferenceRulesDisabled != current?.antiInterferenceRulesDisabled {
            antiInterferenceRulesDisabled = CodableColumn.encode(profile.antiInterferenceRulesDisabled)
        }
        if profile.availablePlatesKg != current?.availablePlatesKg {
            availablePlatesKg = CodableColumn.encode(profile.availablePlatesKg)
        }
        if profile.trainingBreaks != current?.trainingBreaks {
            trainingBreaks = CodableColumn.encode(profile.trainingBreaks)
        }
    }

    /// The enumerations kept as text: an unknown value reads back through its fallback.
    private func applyEnumColumns(_ profile: UserProfile, replacing current: UserProfile?) {
        if profile.sex != current?.sex { sex = profile.sex.rawValue }
        if profile.strengthLevel != current?.strengthLevel { strengthLevel = profile.strengthLevel.rawValue }
        if profile.runningLevel != current?.runningLevel { runningLevel = profile.runningLevel.rawValue }
        if profile.equipmentAccess != current?.equipmentAccess { equipmentAccess = profile.equipmentAccess.rawValue }
        if profile.weightUnit != current?.weightUnit { weightUnit = profile.weightUnit.rawValue }
        if profile.theme != current?.theme { theme = profile.theme.rawValue }
        if profile.appearance != current?.appearance { appearance = profile.appearance.rawValue }
        if current == nil || profile.trainingAge != current?.trainingAge { trainingAge = profile.trainingAge?.rawValue }
    }

    /// The columns written as is: numbers, dates, booleans, free text.
    private func applyPlainColumns(_ profile: UserProfile) {
        firstName = profile.firstName
        birthDate = profile.birthDate
        heightCm = profile.heightCm
        weightKg = profile.weightKg
        targetWeightKg = profile.targetWeightKg
        focus = profile.focus
        trainingDaysPerWeek = profile.trainingDaysPerWeek
        adaptationEnabled = profile.adaptationEnabled
        upperIncrementKg = profile.upperIncrementKg
        lowerIncrementKg = profile.lowerIncrementKg
        barWeightKg = profile.barWeightKg
        womenBarWeightKg = profile.womenBarWeightKg
        ezBarWeightKg = profile.ezBarWeightKg
        trapBarWeightKg = profile.trapBarWeightKg
        trainingAgeSetAt = profile.trainingAgeSetAt
        defaultRestSeconds = profile.defaultRestSeconds
        autoWarmupEnabled = profile.autoWarmupEnabled
        morningScoreNotification = profile.morningScoreNotification
        morningScoreDeadlineMinutes = profile.morningScoreDeadlineMinutes
        supplementRemindersEnabled = profile.supplementRemindersEnabled
        restTimerNotificationEnabled = profile.restTimerNotificationEnabled
        sleepGoalMinutes = profile.sleepGoalMinutes
        weekdayWakeMinutes = profile.weekdayWakeMinutes
        weekendWakeMinutes = profile.weekendWakeMinutes
        bedtimeReminderEnabled = profile.bedtimeReminderEnabled
        bedtimeReminderLeadMinutes = profile.bedtimeReminderLeadMinutes
        onboardingCompletedAt = profile.onboardingCompletedAt
        activeProgramID = profile.activeProgramID
        deloadWeekStartedAt = profile.deloadWeekStartedAt
        deloadDeclinedAt = profile.deloadDeclinedAt
        updatedAt = profile.updatedAt
    }

    public func toDomain() -> UserProfile {
        UserProfile(
            id: id, firstName: firstName, sex: .stored(sex, default: .unspecified), birthDate: birthDate, heightCm: heightCm,
            weightKg: weightKg, targetWeightKg: targetWeightKg,
            strengthLevel: .stored(strengthLevel, default: .beginner), runningLevel: .stored(runningLevel, default: .beginner),
            trainingAge: trainingAge.flatMap(TrainingAge.init(rawValue:)), trainingAgeSetAt: trainingAgeSetAt,
            focus: focus, trainingDaysPerWeek: trainingDaysPerWeek,
            restWeekdays: CodableColumn.decode([Weekday].self, from: restWeekdays, default: []),
            equipmentAccess: .stored(equipmentAccess, default: .fullGym),
            painAreas: CodableColumn.decode([PainArea].self, from: painAreas, default: []),
            weightUnit: .stored(weightUnit, default: .kg), adaptationEnabled: adaptationEnabled,
            antiInterferenceRulesDisabled: CodableColumn.decode([AntiInterferenceRule].self, from: antiInterferenceRulesDisabled,
                                                                default: []),
            upperIncrementKg: upperIncrementKg, lowerIncrementKg: lowerIncrementKg, barWeightKg: barWeightKg,
            womenBarWeightKg: womenBarWeightKg, ezBarWeightKg: ezBarWeightKg, trapBarWeightKg: trapBarWeightKg,
            availablePlatesKg: CodableColumn.decode([Double].self, from: availablePlatesKg, default: []),
            defaultRestSeconds: defaultRestSeconds, autoWarmupEnabled: autoWarmupEnabled, theme: .stored(theme, default: .amber),
            appearance: .stored(appearance, default: .light),
            morningScoreNotification: morningScoreNotification, morningScoreDeadlineMinutes: morningScoreDeadlineMinutes,
            supplementRemindersEnabled: supplementRemindersEnabled, restTimerNotificationEnabled: restTimerNotificationEnabled,
            sleepGoalMinutes: sleepGoalMinutes, weekdayWakeMinutes: weekdayWakeMinutes, weekendWakeMinutes: weekendWakeMinutes,
            bedtimeReminderEnabled: bedtimeReminderEnabled, bedtimeReminderLeadMinutes: bedtimeReminderLeadMinutes,
            onboardingCompletedAt: onboardingCompletedAt, activeProgramID: activeProgramID,
            deloadWeekStartedAt: deloadWeekStartedAt, deloadDeclinedAt: deloadDeclinedAt,
            trainingBreaks: CodableColumn.decodeList(TrainingBreak.self, from: trainingBreaks), createdAt: createdAt, updatedAt: updatedAt)
    }
}
