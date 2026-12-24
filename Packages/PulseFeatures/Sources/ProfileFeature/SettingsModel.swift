import Foundation
import Observation
import PulseDomain
import PulseServices

/// The state of the Settings screen (spec M7 §15): the profile, the state of Apple Health reading and of notifications. Each
/// setting is written through `update`, so through `SettingsService`; after a write, `onProfileSaved` tells the app (theme,
/// first name) and the Profile page.
@MainActor
@Observable
public final class SettingsModel {
    public private(set) var profile: UserProfile?
    public private(set) var health: HealthReadStatus?
    public private(set) var notificationsDenied = false
    public private(set) var errorMessage: String?
    /// One more failure: the same error seen again is announced again.
    public private(set) var failureCount = 0
    public private(set) var isRefreshingHealth = false
    /// False until access to Apple Health has ever been requested on this device (step skipped in onboarding): the section
    /// offers « Connecter Apple Santé ». HealthKit does not say whether reading is granted: this is not a « connecté » state.
    public private(set) var healthAccessRequested = true
    /// True while the access request runs: the button stays inactive.
    public private(set) var isConnectingHealth = false
    public private(set) var hasLoaded = false
    /// Voice announcements at each kilometer of the run; a per-device setting, outside the profile.
    public private(set) var announcesKilometres = true
    /// « Son de fin de repos » and « Bips 3-2-1 »; per-device settings, outside the profile.
    public private(set) var restEndSound = true
    public private(set) var countdownBeeps = false
    public private(set) var recordSound = true
    /// "Share anonymous usage statistics": a per-device setting, outside the profile, on by default.
    public private(set) var usageStatistics = true
    /// The sleep plan (usual wake-ups, recommended bedtime): read again on load and after each saved setting.
    public private(set) var sleepPlan: SleepPlan?
    /// The check-in reminder, set per device; `nil`: the app does not offer it.
    public internal(set) var checkInReminder: CheckInReminderSettings?
    /// The week recap reminder, set per device; `nil`: the app does not offer it.
    public internal(set) var weekReviewReminder: WeekReviewReminderSettings?
    /// « Tenir compte de mon cycle », set per device (#243); `nil`: the app does not offer it.
    public internal(set) var considersCycle: Bool?
    /// What the periods read in Apple Health say, when the setting is on.
    public internal(set) var cycleReading: CycleReading?
    /// True while the menstrual flow access request runs: the switch stays inactive.
    public internal(set) var isChangingCycle = false

    /// The last profile read or saved, without the settings shown ahead of time: it says whether a write changed anything.
    @ObservationIgnored private var stored: UserProfile?
    /// The last write started: the next one waits for it to finish (issue #234).
    @ObservationIgnored private var lastWrite: Task<Void, Never>?
    /// The changes not written yet, in call order: a landed write shows its saved profile with these on top, so a queued tap
    /// never flashes off the screen (issue #234).
    @ObservationIgnored private var pendingChanges: [(id: Int, change: @Sendable (inout UserProfile) -> Void)] = []
    @ObservationIgnored private var nextWriteID = 0

    @ObservationIgnored let environment: ProfileEnvironment
    @ObservationIgnored private let onProfileSaved: @MainActor (UserProfile) -> Void

    public init(environment: ProfileEnvironment, onProfileSaved: @escaping @MainActor (UserProfile) -> Void) {
        self.environment = environment
        self.onProfileSaved = onProfileSaved
    }

    /// Reads the profile, the Apple Health state and the notification state again.
    public func load() async {
        announcesKilometres = environment.runPreferences.announcesKilometres
        restEndSound = environment.restSounds.restEndSound
        countdownBeeps = environment.restSounds.countdownBeeps
        recordSound = environment.restSounds.recordSound
        usageStatistics = environment.analyticsPreferences.isEnabled
        checkInReminder = environment.checkInReminders?.settings
        weekReviewReminder = environment.weekReviewReminders?.settings
        considersCycle = environment.cycle?.isEnabled
        do {
            let loaded = try await environment.settings.load()
            profile = loaded
            stored = loaded
            errorMessage = nil
        } catch {
            fail(error as? SettingsError == .noProfile
                ? Self.message(for: error)
                : String(localized: "Pulse n'a pas pu lire tes réglages.", bundle: .module))
        }
        sleepPlan = await environment.sleepPlan()
        await readHealth()
        healthAccessRequested = await environment.healthAccess?.wasRequested() ?? true
        cycleReading = await environment.cycle?.reading(at: environment.now())
        await refreshNotificationStatus()
        hasLoaded = true
    }

    /// Writes the setting for voice announcements during the run; it applies from the next run.
    public func setAnnouncesKilometres(_ on: Bool) {
        environment.runPreferences.setAnnouncesKilometres(on)
        announcesKilometres = on
    }

    /// Writes « Son de fin de repos »; it applies from the next rest, including in the current session.
    public func setRestEndSound(_ on: Bool) {
        environment.restSounds.setRestEndSound(on)
        restEndSound = on
    }

    /// Writes « Bips 3-2-1 »; it applies from the next countdown.
    public func setCountdownBeeps(_ on: Bool) {
        environment.restSounds.setCountdownBeeps(on)
        countdownBeeps = on
    }

    /// Writes « Son des records »; it applies from the next validated set.
    public func setRecordSound(_ on: Bool) {
        environment.restSounds.setRecordSound(on)
        recordSound = on
    }

    /// Writes "Share anonymous usage statistics": off, not a single event leaves the iPhone from the next one on.
    public func setUsageStatistics(_ on: Bool) {
        environment.analyticsPreferences.setEnabled(on)
        usageStatistics = on
    }

    /// Applies a setting: the screen shows it right away, then takes the saved profile. An error shows its message and reads
    /// the stored profile again: the screen does not keep a refused value. `onProfileSaved` fires only if the profile changed.
    /// Writes run one by one, in call order: the displayed profile is always the one from the last finished write, never one
    /// from an older write that came back after it (issue #234).
    public func update(_ change: @escaping @Sendable (inout UserProfile) -> Void) async {
        if var shown = profile {
            change(&shown)
            profile = shown
        }
        let id = nextWriteID
        nextWriteID += 1
        pendingChanges.append((id, change))
        let previous = lastWrite
        let write = Task { @MainActor [weak self] in
            await previous?.value
            await self?.write(change, id: id)
        }
        lastWrite = write
        await write.value
    }

    private func write(_ change: @escaping @Sendable (inout UserProfile) -> Void, id: Int) async {
        do {
            let saved = try await environment.settings.update(change)
            pendingChanges.removeAll { $0.id == id }
            let changed = saved != stored
            profile = showingPending(on: saved)
            stored = saved
            errorMessage = nil
            if changed { onProfileSaved(saved) }
            sleepPlan = await environment.sleepPlan()
        } catch {
            pendingChanges.removeAll { $0.id == id }
            fail(Self.message(for: error))
            if let reread = try? await environment.settings.load() {
                profile = showingPending(on: reread)
                stored = reread
            }
        }
    }

    /// The stored profile with the changes still waiting for their write.
    private func showingPending(on stored: UserProfile) -> UserProfile {
        pendingChanges.reduce(into: stored) { profile, pending in pending.change(&profile) }
    }

    /// The message of a refused setting does not carry from one page to another: each Settings page clears it when it opens
    /// and when it closes.
    public func dismissError() {
        errorMessage = nil
    }

    /// Reads again what may have changed outside Settings (access requested from Diagnostic, a read of the day) without
    /// reading the profile again: the Apple Health state, the access request and the periods read.
    public func refreshHealthState() async {
        await readHealth()
        healthAccessRequested = await environment.healthAccess?.wasRequested() ?? true
        await refreshCycleReading()
    }

    /// The weight unit (kilos or pounds). It applies to the screen right away; the bars, plates and increments still at their
    /// default values take those of the new unit (`WeightUnitDefaults`). If refused, the stored unit comes back.
    public func setWeightUnit(_ unit: WeightUnit) async {
        PulseUnits.setWeightUnit(unit)
        await update { WeightUnitDefaults.switchUnit(of: &$0, to: unit) }
        if let stored = profile?.weightUnit { PulseUnits.setWeightUnit(stored) }
    }

    /// The height typed, in centimeters: « 178 » or « 178,5 »; an empty field clears the height, unreadable text is refused like
    /// a height out of bounds.
    public func commitHeight(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            await update { $0.heightCm = nil }
            return
        }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        guard normalized.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }), let height = Double(normalized),
              height.isFinite else {
            fail(Self.message(for: SettingsError.invalidHeight))
            return
        }
        await update { $0.heightCm = height }
    }

    /// The height chosen in feet and inches, already converted to centimeters; `nil` clears it. Out of bounds, the refusal is
    /// given in feet and inches, not in centimeters.
    public func commitImperialHeight(_ centimeters: Double?) async {
        if let centimeters, !SettingsService.heightRange.contains(centimeters) {
            fail(String(localized: "Entre une taille entre 3 pieds 4 pouces et 8 pieds 2 pouces.", bundle: .module))
            return
        }
        await update { $0.heightCm = centimeters }
    }

    /// « Relire maintenant »: starts the day's run, then reads the state from the cache. A call during a read is ignored.
    public func refreshHealth() async {
        guard !isRefreshingHealth else { return }
        isRefreshingHealth = true
        defer { isRefreshingHealth = false }
        await environment.refreshHealth()
        await readHealth()
    }

    /// « Connecter Apple Santé »: the onboarding access request, then the run of the day as on return to the foreground, so that
    /// a measured score arrives without restarting the app. A call during a request is ignored; a request that fails (Apple
    /// Health unavailable) shows its message and keeps the offer.
    public func connectHealth() async {
        guard let access = environment.healthAccess, !isConnectingHealth else { return }
        isConnectingHealth = true
        defer { isConnectingHealth = false }
        do {
            try await access.request()
        } catch {
            fail(String(localized: "Pulse n'a pas pu accéder à Apple Santé.", bundle: .module))
            return
        }
        healthAccessRequested = true
        errorMessage = nil
        await refreshHealth()
    }

    /// Reads the notification permission again: on return from the iOS settings, the message follows. If not requested yet, it
    /// does not show the link: Pulse requests it when a notification is turned on.
    public func refreshNotificationStatus() async {
        notificationsDenied = await environment.notificationStatus() == .denied
    }

    /// A notification switch (morning score, supplement reminders, end of rest). When on, it is written, then asks iOS for
    /// permission if it has not been given yet; if denied (now or before), it turns off again and the link to the iOS
    /// settings is shown.
    public func setNotification(_ isOn: Bool, apply: @escaping @Sendable (inout UserProfile, Bool) -> Void) async {
        await update { apply(&$0, isOn) }
        guard isOn else { return }
        let granted = switch await environment.notificationStatus() {
        case .authorized: true
        case .denied: false
        case .notDetermined: await environment.requestNotificationAuthorization()
        }
        notificationsDenied = !granted
        if !granted { await update { apply(&$0, false) } }
    }

    func fail(_ message: String) {
        errorMessage = message
        failureCount += 1
    }

    /// A cache read that fails keeps the previous state.
    private func readHealth() async {
        if let status = try? await HealthReadStatus.read(cache: environment.healthCache) { health = status }
    }

    static func message(for error: any Error) -> String {
        switch error as? SettingsError {
        case .invalidHeight: String(localized: "Entre une taille entre 100 et 250 centimètres.", bundle: .module)
        case .invalidIncrement: String(localized: "L'incrément doit être positif.", bundle: .module)
        case .invalidRest: String(localized: "Choisis un repos de 60, 90, 120 ou 180 secondes.", bundle: .module)
        case .invalidDeadline: String(localized: "Choisis une heure entre 6 heures et 12 heures.", bundle: .module)
        case .invalidPlates: ProfileUnits.invalidPlatesMessage(units: .current)
        case .noProfile: String(localized: "Ton profil est introuvable.", bundle: .module)
        case .invalidSleepGoal, .invalidWakeTime, .invalidBedtimeLead, nil:
            String(localized: "Pulse n'a pas pu enregistrer ce réglage.", bundle: .module)
        }
    }
}

// MARK: - Sleep

/// What the « Sommeil » section shows and writes. Showing never writes anything: a value from iCloud outside the choices is
/// shown on the closest choice, or as « Selon mes nuits », and stays stored as is until the next gesture.
extension SettingsModel {
    /// The starting wake-ups of a « Heure choisie »: 07:00 on weekdays, 09:00 on weekends, whatever the usual wake-up (a time
    /// taken from Apple Health is never written to the profile).
    nonisolated static let defaultWeekdayWake = 7 * 60
    nonisolated static let defaultWeekendWake = 9 * 60

    /// The goal shown: brought within bounds (`SleepGoal.minutes(of:)`), then onto the closest choice.
    nonisolated static func shownSleepGoal(_ profile: UserProfile) -> Int {
        let goal = SleepGoal.minutes(of: profile)
        return SettingsService.sleepGoalChoices.min { abs($0 - goal) < abs($1 - goal) } ?? goal
    }

    /// The lead shown: the profile's if it is one of the choices, otherwise 30 minutes.
    nonisolated static func shownLead(_ profile: UserProfile) -> Int {
        profile.bedtimeReminderLeadMinutes.flatMap { SettingsService.bedtimeLeadChoices.contains($0) ? $0 : nil }
            ?? SleepPlan.defaultLeadMinutes
    }

    /// The group's chosen wake-up, if within bounds; otherwise `nil`, shown as « Selon mes nuits » like `SleepPlan` does.
    nonisolated static func chosenWake(_ profile: UserProfile, weekend: Bool) -> Int? {
        (weekend ? profile.weekendWakeMinutes : profile.weekdayWakeMinutes)
            .flatMap { SettingsService.wakeRange.contains($0) ? $0 : nil }
    }

    /// A wake-up ready to write: rounded to 5 minutes, brought between 04:00 and 12:00.
    nonisolated static func snappedWake(_ minutes: Int) -> Int {
        let step = SettingsService.wakeStepMinutes
        let rounded = Int((Double(minutes) / Double(step)).rounded()) * step
        return min(max(rounded, SettingsService.wakeRange.lowerBound), SettingsService.wakeRange.upperBound)
    }

    /// The « Selon mes nuits » choice (`chosen` false) writes `nil`, never the measured time; « Heure choisie » writes the fixed
    /// starting wake-up (07:00 on weekdays, 09:00 on weekends). The choice already in place writes nothing.
    func chooseWake(_ chosen: Bool, weekend: Bool) async {
        guard let profile else { return }
        if chosen {
            guard Self.chosenWake(profile, weekend: weekend) == nil else { return }
            await setWake(weekend ? Self.defaultWeekendWake : Self.defaultWeekdayWake, weekend: weekend)
        } else {
            guard (weekend ? profile.weekendWakeMinutes : profile.weekdayWakeMinutes) != nil else { return }
            await update { $0.setWake(nil, weekend: weekend) }
        }
    }

    /// Writes the chosen wake-up, rounded to 5 minutes.
    func setWake(_ minutes: Int, weekend: Bool) async {
        let wake = Self.snappedWake(minutes)
        await update { $0.setWake(wake, weekend: weekend) }
    }

    /// The `DatePicker` time: the wake-up, today, in the environment's calendar.
    func wakeDate(_ minutes: Int) -> Date {
        let calendar = environment.calendar
        let today = calendar.startOfDay(for: environment.now())
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: today) ?? today
    }

    /// The minutes after midnight of a `DatePicker` time.
    func wakeMinutes(of date: Date) -> Int {
        let parts = environment.calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// From 04:00 to 12:00, today.
    var wakeDateRange: ClosedRange<Date> {
        wakeDate(SettingsService.wakeRange.lowerBound)...wakeDate(SettingsService.wakeRange.upperBound)
    }
}

extension UserProfile {
    /// The wake-up chosen on weekdays or weekends; `nil`: based on the nights.
    mutating func setWake(_ minutes: Int?, weekend: Bool) {
        if weekend { weekendWakeMinutes = minutes } else { weekdayWakeMinutes = minutes }
    }
}
