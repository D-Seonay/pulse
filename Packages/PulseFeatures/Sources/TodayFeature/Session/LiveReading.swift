import Foundation
import PulseDomain
import PulseServices

/// Ce que l'accueil lit en plus du score pour parler de la séance en direct : la séance en cours, le bilan de celle du jour, et
/// l'historique et les réglages des exercices du jour, qui permettent de dire les hausses de charge sans rien écrire.
struct LiveReading {
    var inProgressTitle: String?
    var done: DoneCard?
    /// Une course est terminée aujourd'hui, quelle que soit sa source.
    var runDone = false
    var history: [ExerciseReference: [WorkoutSet]] = [:]
    var settings: [ExerciseReference: ExerciseSettings] = [:]
    /// Les dernières séances de chaque exercice du jour : une reprise ou des échecs répétés remplacent la hausse.
    var recent: [ExerciseReference: [RecentExerciseSession]] = [:]
    /// Les exercices du jour en plateau (`PlateauDetector`) : leurs charges baissent de 10 %.
    var plateaus: Set<ExerciseReference> = []
    /// Un jour de course : le meilleur effort récent, d'où vient l'allure cible (`RunPaceReferences`) ; `nil` sinon.
    var paceSource: RunPaceEffort?
}

extension TodayEnvironment {
    /// Relit la séance en cours, le bilan du jour et l'historique des exercices de `plannedDay`, avec leurs plateaux lus dans
    /// `directory`. Une lecture qui échoue garde la valeur de `previous`.
    func readLive(plannedDay: PlannedDay, previous: LiveReading, directory: ExerciseDirectory) async -> LiveReading {
        var reading = previous
        reading.inProgressTitle = await activeSession.current()?.title
        let start = calendar.startOfDay(for: now())
        if let end = calendar.date(byAdding: .day, value: 1, to: start),
           let today = try? await workouts.sessions(from: start, to: end) {
            reading.done = DoneCard.latest(in: today)
            reading.runDone = today.contains { $0.kind == .run && $0.status == .completed }
        }
        if case .run = plannedDay {
            reading.paceSource = await RunPaceReferences.best(workouts: workouts, store: runEfforts, now: now(), calendar: calendar)
        } else {
            reading.paceSource = nil
        }
        reading.history = [:]
        reading.settings = [:]
        reading.recent = [:]
        let references = plannedDay.routineDay?.exercises.map(\.exercise) ?? []
        let now = now()
        let from = calendar.date(byAdding: .day, value: -PlateauDetector.planningHistoryDays, to: now) ?? .distantPast
        if let sessions = try? await workouts.sessions(from: from, to: now) {
            reading.plateaus = PlateauDetector.plateaus(of: references, in: sessions, directory: directory, now: now,
                                                        calendar: calendar)
        }
        for reference in references {
            let history = (try? await workouts.lastSets(for: reference)) ?? previous.history[reference]
            reading.history[reference] = history
            reading.settings[reference] = (try? await exerciseSettings.settings(for: reference)) ?? previous.settings[reference]
            reading.recent[reference] = (try? await workouts.planningSessions(
                for: reference, startedBefore: .distantFuture, lastSets: history ?? []))
                ?? previous.recent[reference]
        }
        return reading
    }
}
