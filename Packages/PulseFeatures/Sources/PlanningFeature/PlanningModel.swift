import Foundation
import Observation
import PulseDomain
import PulseServices
import TrainFeature

/// The state of the Planning tab (spec M6 §7): the dated week, the streak, the moves.
@MainActor
@Observable
public final class PlanningModel {
    public private(set) var overview: PlanningOverview?
    public internal(set) var errorMessage: String?
    public private(set) var hasLoaded = false
    /// The day whose new place is being chosen (« Déplacer à… »).
    public var moving: PlanningDay?
    /// The missed day whose catch-up day is being chosen (« Rattraper… »).
    public var catchingUp: PlanningDay?
    /// The break being chosen or changed in the « Faire une pause » sheet; `nil` when the sheet is closed.
    public var breakDraft: TrainingBreakDraft?

    @ObservationIgnored let environment: PlanningEnvironment
    @ObservationIgnored private var isLoading = false
    /// A request that arrived during a read: the read in progress does another one at the end.
    @ObservationIgnored private var needsReload = false

    public init(environment: PlanningEnvironment) {
        self.environment = environment
    }

    /// Reads the week and the streak again. A call during a read returns right away, and the read in progress does
    /// another one at the end (a session deleted or imported in the meantime is seen); if the read fails, the screen keeps its last
    /// state and shows an error.
    public func load() async {
        guard !isLoading else {
            needsReload = true
            return
        }
        isLoading = true
        defer { isLoading = false }
        repeat {
            needsReload = false
            do {
                overview = try await environment.service.overview()
                errorMessage = nil
            } catch {
                errorMessage = String(localized: "Pulse n'a pas pu lire ton planning.", bundle: .module)
            }
        } while needsReload
        hasLoaded = true
    }

    /// Reads the week again after an action. A successful read clears `errorMessage`, so the message of an action that
    /// failed is set back after it: otherwise it would flash and disappear, as if the action had worked.
    func reloadKeepingActionError() async {
        let actionError = errorMessage
        await load()
        if let actionError { errorMessage = actionError }
    }

    public var days: [PlanningDay] { overview?.days ?? [] }

    public var today: PlanningDay? { days.first(where: \.isToday) }

    public var streak: StreakSummary? { overview?.streak }

    /// The days `day` can go to: the other movable days of the week, as long as one of the two has a session.
    public func targets(for day: PlanningDay) -> [PlanningDay] {
        guard day.isMovable else { return [] }
        return days.filter { $0.id != day.id && $0.isMovable && ($0.routine != nil || day.routine != nil) }
    }

    /// Swaps the sessions of two days, then reads the week again.
    public func swap(_ day: PlanningDay, with target: PlanningDay) async {
        do {
            try await environment.service.swap(day.date, target.date)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu déplacer cette séance.", bundle: .module)
        }
        moving = nil
        await reloadKeepingActionError()
    }

    /// True for an upcoming day that an anti-interference rule changed: « Garder le jour prévu » gives it back to the template week.
    public func canKeepPlanned(_ day: PlanningDay) -> Bool {
        day.isMovable && day.scheduled.map(AntiInterference.isRule) == true
    }

    /// Refuses what a rule placed on that day (spec M6 §9), then reads the week again.
    public func keepPlanned(_ day: PlanningDay) async {
        do {
            try await environment.service.keepPlanned(day.date)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu garder le jour prévu.", bundle: .module)
        }
        await reloadKeepingActionError()
    }

    /// The reminder of the « même jour » rule (spec M6 §9), if it is not disabled; `nil` otherwise.
    public func spacingReminder(for day: PlanningDay) -> String? {
        let disabled = overview?.profile?.antiInterferenceRulesDisabled.contains(.sameDayOrdering) == true
        guard !disabled, AntiInterference.needsSpacing(day) else { return nil }
        return String(localized: "Au moins 6 h entre les deux, la plus technique le matin.", bundle: .module)
    }

    /// Restores the template week, then reads the week again.
    public func restoreWeek() async {
        do {
            try await environment.service.restoreWeek()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu rétablir la semaine.", bundle: .module)
        }
        await reloadKeepingActionError()
    }

    /// The screen a day opens: the strength session done, otherwise the run or the ride; `nil` without a session done.
    public func destination(for day: PlanningDay) -> PlanningDestination? {
        PlanningDestination.detail(of: day.sessions.map { ($0.id, $0.kind) })
    }

    public func sessionDetailModel(sessionID: UUID) -> SessionDetailModel {
        SessionDetailModel(environment: environment.train, sessionID: sessionID)
    }

    public func activityDetailModel(sessionID: UUID) -> ActivityDetailModel {
        ActivityDetailModel(environment: environment, sessionID: sessionID)
    }

    public func monthModel() -> MonthModel {
        MonthModel(environment: environment, streak: streak, historyStart: overview?.historyStart)
    }

    // MARK: - Texts

    /// « Semaine du 16 novembre ».
    public var weekTitle: String {
        guard let first = days.first?.date else { return "" }
        let day = environment.text(of: first) { $0.day().month(.wide) }
        return String(localized: "Semaine du \(day)", bundle: .module)
    }

    /// « lun. ».
    public func weekdayText(_ day: PlanningDay) -> String {
        environment.text(of: day.date) { $0.weekday(.abbreviated) }
    }

    /// « 16 ».
    public func dayNumber(_ day: PlanningDay) -> String {
        environment.text(of: day.date) { $0.day() }
    }

    /// The planned session, otherwise the session done, otherwise « Repos ». A day validated by another routine's session
    /// (Push done on the Pull day) is named after the session done.
    public func title(of day: PlanningDay) -> String {
        if let routine = day.routine {
            if day.state == .done, let session = sessionDone(insteadOf: routine, on: day) { return session.title }
            return routine.name
        }
        if let session = day.sessions.first { return session.title }
        return day.state == .mandatoryRest
            ? String(localized: "Repos obligatoire", bundle: .module)
            : String(localized: "Repos", bundle: .module)
    }

    /// The strength session that validated a strength day in place of its routine; `nil` when a session of that routine, or
    /// one under its name, was done. Any strength session validates a strength day (spec M6 §4): only the name changes.
    private func sessionDone(insteadOf routine: RoutineDay, on day: PlanningDay) -> WorkoutSession? {
        guard routine.kind == .strength else { return nil }
        let strength = day.sessions.filter { $0.kind == .strength }
        guard !strength.contains(where: { $0.routineDayID == routine.id || $0.title == routine.name }) else { return nil }
        return strength.first { !$0.title.isEmpty }
    }

    /// « Validée · 11 240 kg », « Manquée », « Sortie facile · 45 min », « Déplacée de mardi », « Legs déplacée à samedi »,
    /// « Choisi à l'inscription », or the reason for an anti-interference rule (« Déplacée : 36 h après les jambes »).
    public func detail(of day: PlanningDay) -> String {
        detail(of: day, spoken: false)
    }

    /// The detail of a day as VoiceOver reads it: « Validée, 11 240 kilos », « Sortie facile, 45 minutes », without
    /// middle dot or abbreviation.
    public func spokenDetail(of day: PlanningDay) -> String {
        detail(of: day, spoken: true)
    }

    /// What a session done gave, on the right of its row: « 11 240 kg », « 8,2 km + 5 400 kg »; `nil` without a session done.
    public func resultText(of day: PlanningDay) -> String? {
        guard day.state == .done, !day.sessions.isEmpty else { return nil }
        return day.sessions.map { PlanningText.result(of: $0) }.joined(separator: " + ")
    }

    /// Under the name, in the week row: what is particular about the day (« Manquée », « Sortie facile · 45 min »,
    /// « Déplacée de mardi », « En plus », the reason for a rule). `nil` when there is nothing to say beyond the state on the right:
    /// a validated or simply planned session, an ordinary rest day.
    public func rowSubtitle(of day: PlanningDay) -> String? {
        if day.state == .done, resultText(of: day) != nil {
            return day.routine == nil ? String(localized: "En plus", bundle: .module) : nil
        }
        let text = detail(of: day)
        let ordinary = [String(localized: "Prévue", bundle: .module), String(localized: "Récupération", bundle: .module),
                        String(localized: "Choisi à l'inscription", bundle: .module), ""]
        return ordinary.contains(text) ? nil : text
    }

    /// « mercredi 18, aujourd'hui, Legs, Prévue »: what VoiceOver reads for a day of the strip or the list.
    func accessibilityText(of day: PlanningDay) -> String {
        PlanningText.dayAccessibility(
            weekday: weekdayName(day.date), number: dayNumber(day), isToday: day.isToday, title: title(of: day),
            detail: spokenDetail(of: day))
    }

    private func detail(of day: PlanningDay, spoken: Bool) -> String {
        if day.state == .planned || day.state == .rest, let line = day.scheduled, AntiInterference.isRule(line),
           let reason = line.moveReasonText {
            return reason
        }
        switch day.state {
        case .done:
            let results = day.sessions.map { PlanningText.result(of: $0, spoken: spoken) }
                .joined(separator: spoken ? String(localized: " et ", bundle: .module) : " + ")
            if spoken {
                return day.routine == nil
                    ? String(localized: "En plus, \(results)", bundle: .module)
                    : String(localized: "Validée, \(results)", bundle: .module)
            }
            return day.routine == nil
                ? String(localized: "En plus · \(results)", bundle: .module)
                : String(localized: "Validée · \(results)", bundle: .module)
        case .missed:
            return String(localized: "Manquée", bundle: .module)
        case .caughtUp:
            return caughtUpDetail(of: day)
        case .planned:
            return plannedDetail(of: day, spoken: spoken)
        case .rest:
            return restDetail(of: day)
        case .mandatoryRest:
            return String(localized: "Choisi à l'inscription", bundle: .module)
        case .paused:
            guard let reason = day.pause?.reason else { return String(localized: "Pause", bundle: .module) }
            return spoken ? TrainingBreakText.spokenDayDetail(of: reason) : TrainingBreakText.dayDetail(of: reason)
        }
    }

    /// « Legs déplacée à samedi » for a rest day whose session moved away, « Récupération » otherwise.
    private func restDetail(of day: PlanningDay) -> String {
        if let moved = days.first(where: { $0.movedFrom.map { environment.calendar.isDate($0, inSameDayAs: day.date) } ?? false }),
           let routine = moved.routine {
            return String(localized: "\(routine.name) déplacée à \(weekdayName(moved.date))", bundle: .module)
        }
        return String(localized: "Récupération", bundle: .module)
    }

    /// « Rattrapage de mardi », « Déplacée de mardi », « Sortie facile · 45 min » or « Prévue ».
    private func plannedDetail(of day: PlanningDay, spoken: Bool) -> String {
        if let origin = day.movedFrom {
            return isCaughtUp(origin)
                ? String(localized: "Rattrapage de \(weekdayName(origin))", bundle: .module)
                : String(localized: "Déplacée de \(weekdayName(origin))", bundle: .module)
        }
        guard let routine = day.routine else { return "" }
        return routine.kind == .run ? PlanningText.run(routine, spoken: spoken) : String(localized: "Prévue", bundle: .module)
    }

    /// The icon of a day: the discipline done, otherwise the planned one, otherwise a rest. A paused day shows its break's reason.
    public func icon(of day: PlanningDay) -> String {
        if let session = day.sessions.first { return session.systemImage }
        if day.state == .paused, let reason = day.pause?.reason { return TrainingBreakText.icon(of: reason) }
        if let routine = day.routine { return PlanningText.icon(of: routine.kind) }
        return "moon.zzz"
    }

    /// « samedi ».
    func weekdayName(_ date: Date) -> String {
        environment.text(of: date) { $0.weekday(.wide) }
    }
}
