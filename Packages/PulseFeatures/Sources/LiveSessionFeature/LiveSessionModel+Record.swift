import Foundation
import PulseServices

extension LiveSessionModel {
    /// Le son des records : une série validée qui bat un record de son exercice (charge max, 1RM estimé, répétitions à une
    /// charge déjà faite, comme le récap les comptera) sonne trois notes montantes, après la double vibration de la validation.
    /// Une seule fois par série, avec « Son des records » activé, et jamais pour une séance saisie après coup. Le son suit le
    /// bouton silencieux, comme celui de fin de repos.
    func ringIfRecord(set id: UUID) async {
        guard environment.soundPreferences.recordSound, !session.isPastEntry, !recordSetsRung.contains(id) else { return }
        guard await environment.service.beatsRecord(set: id, in: session) else { return }
        // La série a pu être dévalidée pendant la lecture de l'historique.
        guard session.exercises.contains(where: { exercise in
            exercise.sets.contains { $0.id == id && $0.completedAt != nil }
        }), recordSetsRung.insert(id).inserted else { return }
        sounds.record()
    }
}
