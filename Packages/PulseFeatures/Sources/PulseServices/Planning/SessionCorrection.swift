import Foundation
import PulseContent
import PulseDomain
import PulseRecoveryEngine

/// Une série corrigée dans le détail d'une séance passée (spec M6 §8).
public struct SetCorrection: Sendable, Equatable, Identifiable {
    public var id: UUID
    public var weightKg: Double?
    public var reps: Int?
    public var durationSeconds: Int?
    /// La distance d'une série de cardio, en mètres.
    public var distanceMeters: Double?
    public var rpe: Double?
    /// Vrai pour une série de cardio : elle se corrige en durée et distance, sans charge.
    public var tracksDistance: Bool

    public init(id: UUID, weightKg: Double?, reps: Int?, durationSeconds: Int?, rpe: Double?, distanceMeters: Double? = nil,
                tracksDistance: Bool = false) {
        self.id = id
        self.weightKg = weightKg
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.rpe = rpe
        self.tracksDistance = tracksDistance
    }

    /// Une série d'une machine de cardio du contenu, ou qui porte déjà une distance, se corrige avec sa distance.
    public init(_ set: WorkoutSet, library: ContentLibrary = .bundled) {
        let isCardio = set.exercise.contentID.flatMap(library.exercise(id:))?.pattern.isCardio ?? false
        self.init(id: set.id, weightKg: set.actualWeightKg, reps: set.actualReps, durationSeconds: set.durationSeconds, rpe: set.rpe,
                  distanceMeters: set.distanceMeters, tracksDistance: isCardio || set.distanceMeters != nil)
    }
}

/// What can be corrected in a past session: start and end, note, overall RPE, and for each non-warm-up set the load, reps or
/// held duration and RPE; a set can also be removed. When the times change, the caller rewrites the Apple Health workout
/// (`HealthWorkoutExporter.rewriteWorkout(of:)`).
public struct SessionCorrection: Sendable, Equatable {
    public var note: String
    public var overallRPE: Double?
    /// Les séries hors échauffement, dans l'ordre de la séance.
    public var sets: [SetCorrection]
    public var removedSetIDs: Set<UUID>
    public var startedAt: Date
    public var endedAt: Date

    public init(note: String, overallRPE: Double?, sets: [SetCorrection], removedSetIDs: Set<UUID> = [], startedAt: Date,
                endedAt: Date) {
        self.note = note
        self.overallRPE = overallRPE
        self.sets = sets
        self.removedSetIDs = removedSetIDs
        self.startedAt = startedAt
        self.endedAt = endedAt
    }

    /// La séance telle qu'enregistrée.
    public init(session: WorkoutSession) {
        let times = Self.times(of: session)
        self.init(note: session.note ?? "", overallRPE: session.overallRPE,
                  sets: session.sets.sorted { $0.order < $1.order }.filter { $0.setType != .warmup }.map { SetCorrection($0) },
                  startedAt: times.start, endedAt: times.end)
    }

    /// The proposed start and end: the recorded end, else start plus duration, else the start itself.
    static func times(of session: WorkoutSession) -> (start: Date, end: Date) {
        let end = session.endedAt ?? session.startedAt.addingTimeInterval((session.durationMinutes ?? 0) * 60)
        return (session.startedAt, end)
    }

    /// True when the start or end differs from what the session proposes.
    public func timesChanged(from session: WorkoutSession) -> Bool {
        let times = Self.times(of: session)
        return startedAt != times.start || endedAt != times.end
    }

    /// Why these times cannot be saved, or `nil`.
    public func timesProblem(now: Date) -> String? {
        if endedAt <= startedAt {
            return String(localized: "La fin doit venir après le début.", bundle: .module)
        }
        if endedAt > now {
            return String(localized: "La fin ne peut pas être dans le futur.", bundle: .module)
        }
        return nil
    }

    /// `date` moved to the same relative place in `new` as it had in `old`, clamped inside `new`. An empty `old` maps to its end.
    static func rescaled(_ date: Date, from old: DateInterval, to new: DateInterval) -> Date {
        guard old.duration > 0 else { return new.end }
        let fraction = date.timeIntervalSince(old.start) / old.duration
        let mapped = new.start.addingTimeInterval(fraction * new.duration)
        return min(max(mapped, new.start), new.end)
    }

    /// La séance corrigée, son tonnage recalculé. Les marques de record sont recalculées ensuite par `RecordsService`.
    public func applied(to session: WorkoutSession, loadKind: (ExerciseReference) -> LoadKind, now: Date) -> WorkoutSession {
        var corrected = session
        let byID = Dictionary(sets.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        corrected.sets = session.sets.compactMap { set in
            guard !removedSetIDs.contains(set.id) else { return nil }
            guard let correction = byID[set.id] else { return set }
            var updated = set
            updated.actualWeightKg = correction.weightKg.flatMap { $0 > 0 ? $0 : nil }
            updated.actualReps = correction.reps.flatMap { $0 > 0 ? $0 : nil }
            updated.durationSeconds = correction.durationSeconds.flatMap { $0 > 0 ? $0 : nil }
            updated.distanceMeters = correction.distanceMeters.flatMap { $0 > 0 ? $0 : nil }
            updated.rpe = correction.rpe
            return updated
        }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        corrected.note = trimmed.isEmpty ? nil : trimmed
        corrected.overallRPE = overallRPE
        corrected.tonnageKg = SessionTonnage.kilograms(of: corrected.sets, loadKind: loadKind)
        if timesChanged(from: session), endedAt > startedAt {
            let previous = Self.times(of: session)
            let old = DateInterval(start: previous.start, end: max(previous.start, previous.end))
            let new = DateInterval(start: startedAt, end: endedAt)
            corrected.sets = corrected.sets.map { set in
                var moved = set
                moved.completedAt = set.completedAt.map { Self.rescaled($0, from: old, to: new) }
                return moved
            }
            corrected.startedAt = startedAt
            corrected.endedAt = endedAt
            // Rounded to the minute, like a session finished live.
            corrected.durationMinutes = (endedAt.timeIntervalSince(startedAt) / 60).rounded()
        }
        if corrected != session { corrected.updatedAt = now }
        return corrected
    }
}
