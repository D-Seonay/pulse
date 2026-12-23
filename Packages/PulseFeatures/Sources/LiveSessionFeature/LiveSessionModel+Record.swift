import Foundation
import PulseServices

extension LiveSessionModel {
    /// The record sound: a completed set that beats a record of its exercise (max load, estimated 1RM, reps at a load already done, as
    /// the recap will count them) rings three rising notes, after the double vibration of the completion. Only once per set, with
    /// « Son des records » on, and never for a session entered after the fact. The sound follows the silent switch, like the end-of-rest
    /// one.
    func ringIfRecord(set id: UUID) async {
        guard environment.soundPreferences.recordSound, !session.isPastEntry, !recordSetsRung.contains(id) else { return }
        guard await environment.service.beatsRecord(set: id, in: session) else { return }
        // The set may have been uncompleted while the history was being read.
        guard session.exercises.contains(where: { exercise in
            exercise.sets.contains { $0.id == id && $0.completedAt != nil }
        }), recordSetsRung.insert(id).inserted else { return }
        sounds.record()
    }
}
