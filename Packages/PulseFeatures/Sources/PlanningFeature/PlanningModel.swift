import Foundation
import Observation
import PulseDomain
import PulseServices
import TrainFeature

/// L'état de l'onglet Planning (spec M6 §7) : la semaine datée, la série, les déplacements.
@MainActor
@Observable
public final class PlanningModel {
    public private(set) var overview: PlanningOverview?
    public internal(set) var errorMessage: String?
    public private(set) var hasLoaded = false
    /// Le jour dont on choisit la nouvelle place (« Déplacer à… »).
    public var moving: PlanningDay?
    /// Le jour manqué dont on choisit le jour de rattrapage (« Rattraper… »).
    public var catchingUp: PlanningDay?
    /// The break being chosen or changed in the « Faire une pause » sheet; `nil` when the sheet is closed.
    public var breakDraft: TrainingBreakDraft?

    @ObservationIgnored let environment: PlanningEnvironment
    @ObservationIgnored private var isLoading = false
    /// Une demande arrivée pendant une lecture : la lecture en cours en refait une à la fin.
    @ObservationIgnored private var needsReload = false

    public init(environment: PlanningEnvironment) {
        self.environment = environment
    }

    /// Relit la semaine et la série. Un appel pendant une lecture rend la main tout de suite, et la lecture en cours en refait
    /// une à la fin (une séance supprimée ou importée entre-temps est vue) ; si la lecture échoue, l'écran garde son dernier
    /// état et affiche une erreur.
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

    public var days: [PlanningDay] { overview?.days ?? [] }

    public var today: PlanningDay? { days.first(where: \.isToday) }

    public var streak: StreakSummary? { overview?.streak }

    /// Les jours où `day` peut aller : les autres jours déplaçables de la semaine, pourvu qu'un des deux ait une séance.
    public func targets(for day: PlanningDay) -> [PlanningDay] {
        guard day.isMovable else { return [] }
        return days.filter { $0.id != day.id && $0.isMovable && ($0.routine != nil || day.routine != nil) }
    }

    /// Échange les séances de deux jours, puis relit la semaine.
    public func swap(_ day: PlanningDay, with target: PlanningDay) async {
        do {
            try await environment.service.swap(day.date, target.date)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu déplacer cette séance.", bundle: .module)
        }
        moving = nil
        await load()
    }

    /// Vrai pour un jour à venir qu'une règle anti-interférence a changé : « Garder le jour prévu » le rend à la semaine type.
    public func canKeepPlanned(_ day: PlanningDay) -> Bool {
        day.isMovable && day.scheduled.map(AntiInterference.isRule) == true
    }

    /// Refuse ce qu'une règle a placé ce jour-là (spec M6 §9), puis relit la semaine.
    public func keepPlanned(_ day: PlanningDay) async {
        do {
            try await environment.service.keepPlanned(day.date)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu garder le jour prévu.", bundle: .module)
        }
        await load()
    }

    /// Le rappel de la règle « même jour » (spec M6 §9), si elle n'est pas désactivée ; `nil` sinon.
    public func spacingReminder(for day: PlanningDay) -> String? {
        let disabled = overview?.profile?.antiInterferenceRulesDisabled.contains(.sameDayOrdering) == true
        guard !disabled, AntiInterference.needsSpacing(day) else { return nil }
        return String(localized: "Au moins 6 h entre les deux, la plus technique le matin.", bundle: .module)
    }

    /// Remet la semaine type, puis relit la semaine.
    public func restoreWeek() async {
        do {
            try await environment.service.restoreWeek()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu rétablir la semaine.", bundle: .module)
        }
        await load()
    }

    /// L'écran qu'ouvre un jour : la séance de musculation faite, sinon la course ou le vélo ; `nil` sans séance faite.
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

    // MARK: - Textes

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

    /// La séance prévue, sinon la séance faite, sinon « Repos ».
    public func title(of day: PlanningDay) -> String {
        if let routine = day.routine { return routine.name }
        if let session = day.sessions.first { return session.title }
        return day.state == .mandatoryRest
            ? String(localized: "Repos obligatoire", bundle: .module)
            : String(localized: "Repos", bundle: .module)
    }

    /// « Validée · 11 240 kg », « Manquée », « Sortie facile · 45 min », « Déplacée de mardi », « Legs déplacée à samedi »,
    /// « Choisi à l'inscription », ou la raison d'une règle anti-interférence (« Déplacée : 36 h après les jambes »).
    public func detail(of day: PlanningDay) -> String {
        detail(of: day, spoken: false)
    }

    /// Le détail d'un jour tel que VoiceOver le lit : « Validée, 11 240 kilos », « Sortie facile, 45 minutes », sans point
    /// médian ni abréviation.
    public func spokenDetail(of day: PlanningDay) -> String {
        detail(of: day, spoken: true)
    }

    /// Ce qu'une séance faite a donné, à droite de sa ligne : « 11 240 kg », « 8,2 km + 5 400 kg » ; `nil` sans séance faite.
    public func resultText(of day: PlanningDay) -> String? {
        guard day.state == .done, !day.sessions.isEmpty else { return nil }
        return day.sessions.map { PlanningText.result(of: $0) }.joined(separator: " + ")
    }

    /// Sous le nom, dans la ligne de la semaine : ce que le jour a de particulier (« Manquée », « Sortie facile · 45 min »,
    /// « Déplacée de mardi », « En plus », la raison d'une règle). `nil` quand il n'y a rien à dire de plus que l'état de droite :
    /// une séance validée ou simplement prévue, un repos ordinaire.
    public func rowSubtitle(of day: PlanningDay) -> String? {
        if day.state == .done, resultText(of: day) != nil {
            return day.routine == nil ? String(localized: "En plus", bundle: .module) : nil
        }
        let text = detail(of: day)
        let ordinary = [String(localized: "Prévue", bundle: .module), String(localized: "Récupération", bundle: .module),
                        String(localized: "Choisi à l'inscription", bundle: .module), ""]
        return ordinary.contains(text) ? nil : text
    }

    /// « mercredi 18, aujourd'hui, Legs, Prévue » : ce que VoiceOver lit d'un jour de la bande ou de la liste.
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

    /// « Rattrapage de mardi », « Déplacée de mardi », « Sortie facile · 45 min » ou « Prévue ».
    private func plannedDetail(of day: PlanningDay, spoken: Bool) -> String {
        if let origin = day.movedFrom {
            return isCaughtUp(origin)
                ? String(localized: "Rattrapage de \(weekdayName(origin))", bundle: .module)
                : String(localized: "Déplacée de \(weekdayName(origin))", bundle: .module)
        }
        guard let routine = day.routine else { return "" }
        return routine.kind == .run ? PlanningText.run(routine, spoken: spoken) : String(localized: "Prévue", bundle: .module)
    }

    /// L'icône d'un jour : la discipline faite, sinon celle prévue, sinon un repos. A paused day shows its break's reason.
    public func icon(of day: PlanningDay) -> String {
        if let session = day.sessions.first { return PlanningText.icon(of: session.kind) }
        if day.state == .paused, let reason = day.pause?.reason { return TrainingBreakText.icon(of: reason) }
        if let routine = day.routine { return PlanningText.icon(of: routine.kind) }
        return "moon.zzz"
    }

    /// « samedi ».
    func weekdayName(_ date: Date) -> String {
        environment.text(of: date) { $0.weekday(.wide) }
    }
}
