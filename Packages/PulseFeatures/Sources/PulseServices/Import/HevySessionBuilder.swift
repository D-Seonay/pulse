import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Converts a session of the Hevy export into a Pulse session (spec M4 §13.2).
public enum HevySessionBuilder {
    /// `references` maps a Hevy exercise name to the Pulse exercise; absent names are ignored, as are rows without a load,
    /// without reps and without a duration. `nil` when no set remains.
    public static func session(from workout: HevyWorkout, references: [String: ExerciseReference], directory: ExerciseDirectory,
                               now: Date) -> WorkoutSession? {
        var sets: [WorkoutSet] = []
        var notes: [ExerciseNote] = []
        for block in workout.exercises {
            guard let reference = references[block.name] else { continue }
            let name = directory.name(of: reference, fallback: block.name)
            let kept = block.sets.filter(hasValues)
            guard !kept.isEmpty else { continue }
            for row in kept {
                sets.append(WorkoutSet(
                    order: sets.count, exercise: reference, exerciseName: name, setType: setType(row.setType),
                    supersetGroup: block.supersetID.map { $0 + 1 }, actualWeightKg: row.weightKg, actualReps: row.reps,
                    durationSeconds: row.durationSeconds, rpe: row.rpe))
            }
            if let text = block.notes { notes.append(ExerciseNote(exercise: reference, text: text)) }
        }
        guard !sets.isEmpty else { return nil }
        // The export has no time zone offset: around the change to winter time, the end can precede the start. It is brought
        // back to the start, so that the session's interval is never inverted.
        let endedAt = max(workout.endedAt, workout.startedAt)
        return WorkoutSession(
            startedAt: workout.startedAt, endedAt: endedAt, kind: .strength, source: .hevy, status: .completed,
            title: workout.title, note: workout.description,
            tonnageKg: SessionTonnage.kilograms(of: sets, loadKind: directory.loadKind(of:)),
            durationMinutes: endedAt.timeIntervalSince(workout.startedAt) / 60, exerciseNotes: notes, sets: sets,
            createdAt: now, updatedAt: now)
    }

    /// A row the import keeps: a load, reps or a duration.
    static func hasValues(_ row: HevyRow) -> Bool {
        (row.weightKg ?? 0) > 0 || (row.reps ?? 0) > 0 || (row.durationSeconds ?? 0) > 0
    }

    static func setType(_ hevyType: String) -> SetType {
        switch hevyType.trimmingCharacters(in: .whitespaces).lowercased() {
        case "warmup": .warmup
        case "dropset": .drop
        case "failure": .failure
        default: .working
        }
    }
}
