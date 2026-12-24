import Foundation
import PulseDomain

extension LiveSessionModel {
    /// After an abandon: an abandoned session with no completed set is not saved (`ActiveSessionService.abandon`), and its photos must
    /// not stay in iCloud. The abandon deleted them, but an add still in progress could write one after it: the photos model stops its
    /// adds and deletes what remains. A saved session keeps its photos.
    func discardPhotosIfUnsaved(after abandoned: WorkoutSession) async {
        guard abandoned.sets.isEmpty else { return }
        await photos?.discard()
    }
}
