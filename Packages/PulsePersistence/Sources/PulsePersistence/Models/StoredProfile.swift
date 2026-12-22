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
    /// Ajouté en V16 : un profil d'avant se relit sans objectif de poids.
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
    /// Ajouté en V13 : un profil d'avant se relit en clair.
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

    /// Recopie tous les champs sauf `id` et `createdAt`. Une colonne relue par décodage (énumération en texte, liste JSON) n'est
    /// réécrite que si sa valeur de domaine a changé : une valeur écrite par une version plus récente, illisible ici et relue
    /// par son repli, reste telle quelle au lieu d'être effacée sur tous les appareils (#215).
    public func apply(_ profile: UserProfile) {
        let current = toDomain()
        applyPlainColumns(profile)
        applyDecodedColumns(profile, replacing: current)
    }

    /// Les colonnes relues par décodage. `current` est le profil relu avant l'écriture ; `nil` pour une ligne neuve, qui les
    /// écrit toutes.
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

    /// Les énumérations gardées en texte : une valeur inconnue se relit par son repli.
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

    /// Les colonnes écrites telles quelles : nombres, dates, booléens, texte libre.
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
