import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The line under an index entry: the current setting, displayed (« Barre 20 kg · 7 disques ») and spoken by VoiceOver
/// (« Barre 20 kilos, 7 disques »).
struct SettingsSummaryLine: Equatable, Sendable {
    let text: String
    let spoken: String

    init(text: String, spoken: String) {
        self.text = text
        self.spoken = spoken
    }

    /// The same text displayed and spoken.
    init(_ text: String) {
        self.init(text: text, spoken: text)
    }

    /// Pieces displayed separated by a middle dot, spoken separated by a comma.
    init(parts: [SettingsSummaryLine]) {
        self.init(text: parts.map(\.text).joined(separator: " · "), spoken: parts.map(\.spoken).joined(separator: ", "))
    }
}

/// The summaries of the Settings index. Pure functions: they follow the app's language (`PulseLocale`) and units
/// (`PulseUnits`).
enum SettingsSummary {
    // MARK: My profile

    /// « Mathéo · 28 ans · 1,80 m », depending on what is filled in; « À renseigner » with nothing.
    static func profile(_ profile: UserProfile, units: PulseUnits = .current, calendar: Calendar, today: Date) -> SettingsSummaryLine {
        var parts: [SettingsSummaryLine] = []
        if let name = profile.firstName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            parts.append(SettingsSummaryLine(name))
        }
        if let birthDate = profile.birthDate, let years = calendar.dateComponents([.year], from: birthDate, to: today).year,
           years >= 0 {
            parts.append(SettingsSummaryLine(PulseSpoken.count(years, singular: String(localized: "an", bundle: .module),
                                                               plural: String(localized: "ans", bundle: .module))))
        }
        if let centimeters = profile.heightCm { parts.append(height(centimeters, units: units)) }
        guard !parts.isEmpty else { return SettingsSummaryLine(String(localized: "À renseigner", bundle: .module)) }
        return SettingsSummaryLine(parts: parts)
    }

    /// « 1,80 m », spoken « 180 centimètres »; in feet and inches, « 5 pi 11 po », spoken « 5 pieds, 11 pouces ».
    static func height(_ centimeters: Double, units: PulseUnits) -> SettingsSummaryLine {
        switch units.heightUnit {
        case .feetAndInches:
            let height = ImperialHeight(centimeters: centimeters)
            let feet = PulseSpoken.count(height.feet, singular: String(localized: "pied", bundle: .module),
                                         plural: String(localized: "pieds", bundle: .module))
            let inches = PulseSpoken.count(height.inches, singular: String(localized: "pouce", bundle: .module),
                                           plural: String(localized: "pouces", bundle: .module))
            return SettingsSummaryLine(text: String(localized: "\(height.feet) pi \(height.inches) po", bundle: .module),
                                       spoken: "\(feet), \(inches)")
        case .centimeters:
            let metres = (centimeters / 100).formatted(.number.precision(.fractionLength(2)).locale(PulseLocale.current))
            let rounded = Int(centimeters.rounded())
            return SettingsSummaryLine(
                text: String(localized: "\(metres) m", bundle: .module),
                spoken: PulseSpoken.count(rounded, singular: String(localized: "centimètre", bundle: .module),
                                          plural: String(localized: "centimètres", bundle: .module)))
        }
    }

    // MARK: Apple Health

    /// « Non connecté » as long as access has never been requested; « Jamais de donnée reçue »; otherwise « Dernière donnée reçue il
    /// y a 2 h ».
    static func health(accessRequested: Bool, lastRead: Date?, now: Date) -> SettingsSummaryLine {
        guard accessRequested else { return SettingsSummaryLine(String(localized: "Non connecté", bundle: .module)) }
        guard let lastRead else { return SettingsSummaryLine(String(localized: "Jamais de donnée reçue", bundle: .module)) }
        let ago = ago(from: lastRead, to: now)
        return SettingsSummaryLine(text: String(localized: "Dernière donnée reçue \(ago.text)", bundle: .module),
                                   spoken: String(localized: "Dernière donnée reçue \(ago.spoken)", bundle: .module))
    }

    /// « à l'instant » under a minute, then « il y a 12 min », « il y a 2 h » up to two days, « il y a 3 j » beyond.
    static func ago(from date: Date, to now: Date) -> SettingsSummaryLine {
        let minutes = Int(max(0, now.timeIntervalSince(date)) / 60)
        guard minutes >= 1 else { return SettingsSummaryLine(String(localized: "à l'instant", bundle: .module)) }
        let short: String
        let spoken: String
        if minutes < 60 {
            short = String(localized: "\(minutes) min", bundle: .module)
            spoken = PulseSpoken.count(minutes, singular: String(localized: "minute", bundle: .module),
                                       plural: String(localized: "minutes", bundle: .module))
        } else if minutes < 48 * 60 {
            short = String(localized: "\(minutes / 60) h", bundle: .module)
            spoken = PulseSpoken.count(minutes / 60, singular: String(localized: "heure", bundle: .module),
                                       plural: String(localized: "heures", bundle: .module))
        } else {
            let days = minutes / (24 * 60)
            short = String(localized: "\(days) j", bundle: .module)
            spoken = PulseSpoken.count(days, singular: String(localized: "jour", bundle: .module),
                                       plural: String(localized: "jours", bundle: .module))
        }
        return SettingsSummaryLine(text: String(localized: "il y a \(short)", bundle: .module),
                                   spoken: String(localized: "il y a \(spoken)", bundle: .module))
    }

    // MARK: Training

    /// « Séances ajustées · 3 règles actives », « Séances ajustées · aucune règle active », or « Ajustement désactivé ».
    static func adaptation(_ profile: UserProfile) -> SettingsSummaryLine {
        guard profile.adaptationEnabled else { return SettingsSummaryLine(String(localized: "Ajustement désactivé", bundle: .module)) }
        let active = AntiInterferenceRule.allCases.count { !profile.antiInterferenceRulesDisabled.contains($0) }
        let rules = active == 0
            ? String(localized: "aucune règle active", bundle: .module)
            : PulseSpoken.count(active, singular: String(localized: "règle active", bundle: .module),
                                plural: String(localized: "règles actives", bundle: .module))
        return SettingsSummaryLine(parts: [SettingsSummaryLine(String(localized: "Séances ajustées", bundle: .module)),
                                           SettingsSummaryLine(rules)])
    }

    /// « Repos 1 min 30 · échauffement auto », « Repos 2 min · sans échauffement auto ».
    static func session(_ profile: UserProfile) -> SettingsSummaryLine {
        let rest = SettingsSummaryLine(
            text: String(localized: "Repos \(PulseFormat.restDuration(seconds: profile.defaultRestSeconds))", bundle: .module),
            spoken: String(localized: "Repos \(PulseSpoken.duration(seconds: profile.defaultRestSeconds))", bundle: .module))
        let warmup = profile.autoWarmupEnabled
            ? SettingsSummaryLine(text: String(localized: "échauffement auto", bundle: .module),
                                  spoken: String(localized: "échauffement automatique", bundle: .module))
            : SettingsSummaryLine(text: String(localized: "sans échauffement auto", bundle: .module),
                                  spoken: String(localized: "sans échauffement automatique", bundle: .module))
        return SettingsSummaryLine(parts: [rest, warmup])
    }

    /// « Barre 20 kg · 7 disques » (the Olympic bar), « Barre 45 lb · aucun disque ».
    static func equipment(_ profile: UserProfile, units: PulseUnits = .current) -> SettingsSummaryLine {
        let kilograms = profile.barWeightKg(for: .olympic)
        let bar = SettingsSummaryLine(
            text: String(localized: "Barre \(units.weight(kilograms, maxFractionDigits: 1))", bundle: .module),
            spoken: String(localized: "Barre \(PulseSpoken.kilos(kilograms, units: units))", bundle: .module))
        let count = profile.availablePlatesKg.count
        let plates = count == 0
            ? String(localized: "aucun disque", bundle: .module)
            : PulseSpoken.count(count, singular: String(localized: "disque", bundle: .module),
                                plural: String(localized: "disques", bundle: .module))
        return SettingsSummaryLine(parts: [bar, SettingsSummaryLine(plates)])
    }

    /// « Annonces vocales activées » or « Annonces vocales désactivées ».
    static func run(announcesKilometres: Bool) -> SettingsSummaryLine {
        SettingsSummaryLine(announcesKilometres
            ? String(localized: "Annonces vocales activées", bundle: .module)
            : String(localized: "Annonces vocales désactivées", bundle: .module))
    }

    // MARK: App

    /// « Objectif 8 h · coucher conseillé 22:45 » (the weekday bedtime); « Objectif 8 h » with no known wake-up.
    static func sleep(_ profile: UserProfile, weekdayBedtimeMinutes: Int?) -> SettingsSummaryLine {
        let minutes = SettingsModel.shownSleepGoal(profile)
        var parts = [SettingsSummaryLine(
            text: String(localized: "Objectif \(ProfileText.sleepGoal(minutes: minutes))", bundle: .module),
            spoken: String(localized: "Objectif \(ProfileText.sleepGoalSpoken(minutes: minutes))", bundle: .module))]
        if let bedtime = weekdayBedtimeMinutes {
            parts.append(SettingsSummaryLine(
                text: String(localized: "coucher conseillé \(SleepPlan.clockText(minutes: bedtime))", bundle: .module),
                spoken: String(localized: "coucher conseillé \(ProfileText.clockSpoken(minutes: bedtime))", bundle: .module)))
        }
        return SettingsSummaryLine(parts: parts)
    }

    /// The notifications turned on for the page, in its order: « Score du matin, check-in, compléments, fin de repos, bilan de
    /// la semaine »; « Aucune » when all are off. The check-in and recap reminders count only if the app offers them.
    static func notifications(_ profile: UserProfile, checkInReminder: CheckInReminderSettings?,
                              weekReviewReminder: WeekReviewReminderSettings? = nil) -> SettingsSummaryLine {
        var active: [String] = []
        if profile.morningScoreNotification { active.append(String(localized: "score du matin", bundle: .module)) }
        if checkInReminder?.enabled == true { active.append(String(localized: "check-in", bundle: .module)) }
        if profile.supplementRemindersEnabled { active.append(String(localized: "compléments", bundle: .module)) }
        if profile.restTimerNotificationEnabled { active.append(String(localized: "fin de repos", bundle: .module)) }
        if weekReviewReminder?.enabled == true { active.append(String(localized: "bilan de la semaine", bundle: .module)) }
        guard !active.isEmpty else { return SettingsSummaryLine(String(localized: "Aucune", bundle: .module)) }
        let list = active.joined(separator: ", ")
        return SettingsSummaryLine(list.prefix(1).uppercased(with: PulseLocale.current) + list.dropFirst())
    }

    /// « Clair · Ivoire · kg · Français »; the unit is spoken « kilos » or « livres ».
    static func display(_ profile: UserProfile, languageName: String) -> SettingsSummaryLine {
        let unit = SettingsSummaryLine(text: profile.weightUnit.rawValue,
                                       spoken: PulseSpoken.weightUnitName(units: PulseUnits(weightUnit: profile.weightUnit)))
        return SettingsSummaryLine(parts: [SettingsSummaryLine(profile.appearance.title), SettingsSummaryLine(profile.theme.title),
                                           unit, SettingsSummaryLine(languageName)])
    }

    /// « Version 1.0.7 ».
    static func about(appVersion: String) -> SettingsSummaryLine {
        SettingsSummaryLine(String(localized: "Version \(appVersion)", bundle: .module))
    }
}

extension SettingsModel {
    /// The summary of an index entry, from the loaded state.
    func summary(of page: SettingsPage, profile: UserProfile) -> SettingsSummaryLine {
        switch page {
        case .profile: SettingsSummary.profile(profile, calendar: environment.calendar, today: environment.now())
        case .health: SettingsSummary.health(accessRequested: healthAccessRequested, lastRead: health?.lastRead,
                                             now: environment.now())
        case .adaptation: SettingsSummary.adaptation(profile)
        case .session: SettingsSummary.session(profile)
        case .equipment: SettingsSummary.equipment(profile)
        case .run: SettingsSummary.run(announcesKilometres: announcesKilometres)
        case .sleep: SettingsSummary.sleep(profile, weekdayBedtimeMinutes: sleepPlan?.bedtimeMinutes(weekend: false))
        case .notifications: SettingsSummary.notifications(profile, checkInReminder: checkInReminder,
                                                           weekReviewReminder: weekReviewReminder)
        case .display: SettingsSummary.display(profile, languageName: DisplaySettingsSection.languageName)
        case .about: SettingsSummary.about(appVersion: environment.appVersion)
        }
    }
}
