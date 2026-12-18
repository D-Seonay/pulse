import Foundation

extension LiveSessionModel {
    /// Le geste « Supprimer la série » du menu du numéro et du balayage. Une série pas encore faite part tout de suite ; une
    /// série validée attend une confirmation dans `setAwaitingDeletion`, parce que sa suppression efface du travail fait et ne
    /// se défait pas (issue #330).
    public func requestDeleteSet(_ set: UUID) async {
        guard let found = session.exercises.lazy.flatMap(\.sets).first(where: { $0.id == set }) else { return }
        if found.completedAt == nil {
            await deleteSet(set)
        } else {
            setAwaitingDeletion = set
        }
    }

    /// Ferme la confirmation. La carte l'appelle quand la boîte se ferme, et son bouton « Supprimer » appelle `deleteSet(_:)`
    /// avec la série qu'elle présente : la fermeture passe avant la tâche de suppression.
    public func cancelSetDeletion() {
        setAwaitingDeletion = nil
    }
}
