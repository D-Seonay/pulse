import Foundation

extension LiveSessionModel {
    /// The « Supprimer la série » gesture of the number menu and the swipe. A set not yet done goes right away; a completed set waits for
    /// a confirmation in `setAwaitingDeletion`, because deleting it erases work done and cannot be undone (issue #330).
    public func requestDeleteSet(_ set: UUID) async {
        guard let found = session.exercises.lazy.flatMap(\.sets).first(where: { $0.id == set }) else { return }
        if found.completedAt == nil {
            await deleteSet(set)
        } else {
            setAwaitingDeletion = set
        }
    }

    /// Closes the confirmation. The card calls it when the dialog closes, and its « Supprimer » button calls `deleteSet(_:)` with the
    /// set it presents: the dismissal comes before the delete task.
    public func cancelSetDeletion() {
        setAwaitingDeletion = nil
    }
}
