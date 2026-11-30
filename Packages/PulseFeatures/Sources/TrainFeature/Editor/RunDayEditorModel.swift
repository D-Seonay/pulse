import Foundation
import Observation
import PulseDomain
import PulseServices

/// Ce qui empêche d'enregistrer une course.
public enum RunDayEditorError: Error, Equatable, Sendable {
    /// Le programme ou la course n'existe plus.
    case missing
}

/// L'éditeur d'un jour de course : son type et son objectif, une durée, une distance ou rien. Comme pour une routine, les
/// modifications se font sur un brouillon : rien n'est enregistré avant `save()`.
@MainActor
@Observable
public final class RunDayEditorModel {
    public private(set) var day: RoutineDay
    /// Vrai une fois la course lue, qu'elle ait été trouvée ou non.
    public private(set) var hasLoaded = false
    /// Vrai si le programme ou le jour est introuvable, ou si le jour n'est pas une course.
    public private(set) var isMissing = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let environment: TrainEnvironment
    @ObservationIgnored private let programID: UUID
    private var saved: RoutineDay
    /// La dernière durée et la dernière distance réglées : passer d'un objectif à l'autre puis revenir ne perd pas la valeur.
    @ObservationIgnored private var lastMinutes = RunDayRules.defaultMinutes
    @ObservationIgnored private var lastKilometres = RunDayRules.defaultKilometres
    /// La forme du dernier objectif réglé ; `nil` tant qu'aucun ne l'a été (une course lue déjà guidée). Quitter le fractionné
    /// guidé le rend, au lieu de l'objectif par défaut du type.
    @ObservationIgnored private var lastGoalKind: RunGoalKind?
    /// Le dernier fractionné décrit et les dernières longueurs d'effort : couper le guidage, ou passer de la durée à la distance,
    /// puis revenir ne perd rien.
    @ObservationIgnored private var lastIntervals: IntervalWorkout?
    @ObservationIgnored private var lastEffortSeconds = 60
    @ObservationIgnored private var lastEffortMeters = 400

    public init(environment: TrainEnvironment, programID: UUID, dayID: UUID) {
        self.environment = environment
        self.programID = programID
        let placeholder = RoutineDay(id: dayID, order: 0, name: "", kind: .run)
        day = placeholder
        saved = placeholder
    }

    /// Lit la course. Sans effet une fois lue : le brouillon n'est pas défait. Si la lecture échoue, l'écran affiche une erreur.
    public func load() async {
        guard !hasLoaded else { return }
        do {
            let program = try await environment.programs.program(id: programID)
            if let found = program?.days.first(where: { $0.id == day.id }), found.kind == .run {
                day = found
                saved = found
                remember(goal)
            } else {
                isMissing = true
            }
            hasLoaded = true
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire cette course.", bundle: .module)
        }
    }

    // MARK: - Lecture

    /// Le type de la course ; une course enregistrée sans type se lit comme une sortie facile.
    public var type: RunType {
        day.runType ?? RunDayRules.defaultType
    }

    public var goal: RunGoal {
        RunDayEditor.goal(of: day)
    }

    public var goalKind: RunGoalKind {
        goal.kind
    }

    /// Vrai si le brouillon diffère de ce qui est enregistré.
    public var hasChanges: Bool {
        day != saved
    }

    /// Le fractionné guidé ; `nil` pour une course libre, guidée par son objectif.
    public var intervals: IntervalWorkout? {
        day.runIntervals
    }

    /// La forme de l'effort du fractionné : une durée ou une distance.
    public var effortKind: RunGoalKind {
        switch day.runIntervals?.effort {
        case .seconds?: .duration
        case .meters?, nil: .distance
        }
    }

    // MARK: - Brouillon

    /// Change le type : la course prend le nom du nouveau type. Passer au fractionné reprend le dernier fractionné décrit ; le
    /// quitter rend le dernier objectif réglé.
    public func setType(_ type: RunType) {
        let wasGuided = intervals != nil
        if wasGuided { lastIntervals = intervals }
        day = RunDayEditor.setType(type, in: day)
        if let lastIntervals, intervals != nil, !wasGuided {
            day = RunDayEditor.setIntervals(lastIntervals, in: day)
        }
        if wasGuided, intervals == nil { restoreGoal() }
    }

    /// Passe à un objectif de durée, de distance, ou à aucun, en reprenant la dernière valeur réglée pour cette forme.
    public func setGoalKind(_ kind: RunGoalKind) {
        guard kind != goalKind else { return }
        switch kind {
        case .none:
            day = RunDayEditor.setGoal(.none, in: day)
            lastGoalKind = RunGoalKind.none
        case .duration: day = RunDayEditor.setGoal(.minutes(lastMinutes), in: day)
        case .distance: day = RunDayEditor.setGoal(.kilometres(lastKilometres), in: day)
        }
        remember(goal)
    }

    public func setMinutes(_ minutes: Int) {
        day = RunDayEditor.setGoal(.minutes(minutes), in: day)
        remember(goal)
    }

    public func setKilometres(_ kilometres: Double) {
        day = RunDayEditor.setGoal(.kilometres(kilometres), in: day)
        remember(goal)
    }

    /// Guide le fractionné par ses blocs (le dernier décrit, sinon celui proposé par défaut), ou revient à un objectif.
    public func setGuided(_ guided: Bool) {
        guard guided != (intervals != nil) else { return }
        if !guided { lastIntervals = intervals }
        day = RunDayEditor.setIntervals(guided ? lastIntervals ?? .standard : nil, in: day)
        if !guided { restoreGoal() }
    }

    /// Rend le dernier objectif réglé, avec sa dernière valeur ; sans objectif réglé, le jour garde celui de son type.
    private func restoreGoal() {
        switch lastGoalKind {
        case .duration?: day = RunDayEditor.setGoal(.minutes(lastMinutes), in: day)
        case .distance?: day = RunDayEditor.setGoal(.kilometres(lastKilometres), in: day)
        case .none?, nil: break
        }
    }

    /// Modifie le fractionné guidé ; sans effet pour une course libre. Les valeurs sont ramenées dans leurs bornes.
    public func updateIntervals(_ change: (inout IntervalWorkout) -> Void) {
        guard var workout = intervals else { return }
        change(&workout)
        day = RunDayEditor.setIntervals(workout, in: day)
        switch workout.clamped.effort {
        case .seconds(let seconds): lastEffortSeconds = seconds
        case .meters(let meters): lastEffortMeters = meters
        }
    }

    /// Passe l'effort à une durée ou à une distance, en reprenant la dernière valeur réglée pour cette forme. Sans objectif,
    /// rien ne change : un effort a toujours une longueur.
    public func setEffortKind(_ kind: RunGoalKind) {
        guard kind != effortKind else { return }
        switch kind {
        case .none: return
        case .duration: updateIntervals { $0.effort = .seconds(lastEffortSeconds) }
        case .distance: updateIntervals { $0.effort = .meters(lastEffortMeters) }
        }
    }

    // MARK: - Enregistrement

    /// Enregistre la course dans son programme, à sa place.
    public func save() async throws {
        guard !isMissing else { throw RunDayEditorError.missing }
        guard let program = try await environment.programs.program(id: programID),
              program.days.contains(where: { $0.id == day.id }) else { throw RunDayEditorError.missing }
        let updated = ProgramEditor.replaceDay(day, in: program, now: environment.now())
        try await environment.programs.save(updated)
        if let stored = updated.days.first(where: { $0.id == day.id }) {
            day = stored
            saved = stored
        }
    }

    private func remember(_ goal: RunGoal) {
        switch goal {
        case .none: return
        case .minutes(let minutes): lastMinutes = minutes
        case .kilometres(let kilometres): lastKilometres = kilometres
        }
        lastGoalKind = goal.kind
    }
}
