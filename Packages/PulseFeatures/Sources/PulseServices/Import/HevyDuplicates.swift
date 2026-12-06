import Foundation
import PulseDomain

/// Reconnaît, parmi les séances de l'export, celles qui sont déjà en base (#209). L'export Hevy n'a pas de fuseau : ses heures
/// sont lues dans celui de l'appareil, et le même fichier réimporté ailleurs (voyage, second appareil) donne d'autres instants.
/// Une séance est donc reconnue de deux façons :
/// - même titre et début dans la même minute : l'import fait dans ce fuseau ;
/// - sinon, même titre, début décalé d'un écart de fuseau (un multiple de 15 min, 26 h au plus) et mêmes séries : l'import fait
///   depuis un autre fuseau. Chaque séance en base ne sert alors qu'une fois, la plus proche d'abord : deux séances identiques
///   deux jours de suite retrouvent chacune la leur, et une troisième, nouvelle, reste à importer.
enum HevyDuplicates {
    /// Le plus grand écart entre deux fuseaux (UTC−12 à UTC+14).
    static let maxShift: TimeInterval = 26 * 3_600
    /// Les décalages des fuseaux sont des multiples de 15 minutes.
    private static let shiftStepMinutes = 15

    /// Pour chaque séance de `workouts`, l'identifiant de la séance en base qui en est l'import, ou `nil` si elle est nouvelle.
    /// `claimed` : des séances en base déjà reconnues (par un aperçu précédent), qu'un décalage ne peut plus désigner.
    static func matches(_ workouts: [HevyWorkout], in sessions: [WorkoutSession], claimed: Set<UUID> = []) -> [UUID?] {
        let imported = sessions.filter { $0.source == .hevy }
        var byMinute: [SessionKey: UUID] = [:]
        for session in imported {
            byMinute[SessionKey(title: session.title, startedAt: session.startedAt)] = session.id
        }
        var result = workouts.map { byMinute[SessionKey(title: $0.title, startedAt: $0.startedAt)] }
        var taken = claimed.union(result.compactMap { $0 })
        for (index, workout) in workouts.enumerated() where result[index] == nil {
            let candidates = imported.filter { !taken.contains($0.id) && isShiftedImport($0, of: workout) }
            guard let nearest = candidates.min(by: { distance($0, workout) < distance($1, workout) }) else { continue }
            result[index] = nearest.id
            taken.insert(nearest.id)
        }
        return result
    }

    /// Le titre et la minute de début d'une séance de l'export : deux séances qui les partagent n'en font qu'une en base.
    static func sameMinuteKey(of workout: HevyWorkout) -> String {
        "\(minute(workout.startedAt))|\(workout.title)"
    }

    /// Vrai quand `session` peut être l'import de `workout` fait depuis un autre fuseau : même titre, début décalé d'un écart de
    /// fuseau, et ses séries sont celles de `workout`, exercices ignorés à l'import mis à part.
    static func isShiftedImport(_ session: WorkoutSession, of workout: HevyWorkout) -> Bool {
        guard session.source == .hevy, session.title == workout.title, distance(session, workout) <= maxShift else { return false }
        let shift = minute(session.startedAt) - minute(workout.startedAt)
        guard shift != 0, shift.isMultiple(of: shiftStepMinutes) else { return false }
        let stored = session.sets.sorted { $0.order < $1.order }.map(SetValues.init)
        let blocks = workout.exercises.map { $0.sets.filter(HevySessionBuilder.hasValues).map(SetValues.init) }
        return !stored.isEmpty && holds(stored, blocks: blocks)
    }

    private static func distance(_ session: WorkoutSession, _ workout: HevyWorkout) -> TimeInterval {
        abs(session.startedAt.timeIntervalSince(workout.startedAt))
    }

    private static func minute(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 / 60).rounded(.down))
    }

    /// Vrai quand `stored` est la suite des séries de certains blocs de `blocks`, pris entiers et dans l'ordre : l'import garde
    /// ou ignore un exercice en entier. `reachable[n]` : les `n` premières séries de `stored` s'obtiennent avec les blocs déjà vus.
    private static func holds(_ stored: [SetValues], blocks: [[SetValues]]) -> Bool {
        var reachable = [true] + Array(repeating: false, count: stored.count)
        for block in blocks where !block.isEmpty {
            for start in stride(from: stored.count - block.count, through: 0, by: -1) where reachable[start] {
                if Array(stored[start..<start + block.count]) == block { reachable[start + block.count] = true }
            }
        }
        return reachable[stored.count]
    }

    private struct SessionKey: Hashable {
        let title: String
        let minute: Int

        init(title: String, startedAt: Date) {
            self.title = title
            minute = HevyDuplicates.minute(startedAt)
        }
    }

    /// Ce qu'une série garde de l'export, des deux côtés de la comparaison.
    private struct SetValues: Equatable {
        let weightKg: Double?
        let reps: Int?
        let durationSeconds: Int?
        let rpe: Double?
        let type: SetType

        init(_ set: WorkoutSet) {
            weightKg = set.actualWeightKg
            reps = set.actualReps
            durationSeconds = set.durationSeconds
            rpe = set.rpe
            type = set.setType
        }

        init(_ row: HevyRow) {
            weightKg = row.weightKg
            reps = row.reps
            durationSeconds = row.durationSeconds
            rpe = row.rpe
            type = HevySessionBuilder.setType(row.setType)
        }
    }
}
