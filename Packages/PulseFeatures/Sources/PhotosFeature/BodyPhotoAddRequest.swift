import Foundation
import PulseDomain
import PulseServices

/// A request to add a body photo: the suggested pose and, from an empty box, the day that box completes (V2b spec:
/// « Une case vide sert à compléter ce jour »). From « + », the first pose missing today, with no imposed day.
struct BodyPhotoAddRequest: Identifiable {
    let id = UUID()
    let pose: BodyPose
    /// The start of the day of the tapped empty box; `nil` from « + », the date then comes from the photo.
    var day: Date?

    /// The date proposed for a processed image whose metadata (or capture time) gives `proposed`: that one if it falls on the
    /// requested day or no day is requested, otherwise the box's day. It stays editable in the sheet.
    func takenAt(proposed: Date, calendar: Calendar) -> Date {
        guard let day, !calendar.isDate(proposed, inSameDayAs: day) else { return proposed }
        return day
    }

    /// The request for « + »: the first pose, in the order front, side, back, still missing today; front when all three are
    /// already there.
    static func next(in days: [BodyPhotoDay], today: Date, calendar: Calendar) -> BodyPhotoAddRequest {
        let taken = days.first { calendar.isDate($0.day, inSameDayAs: today) }?.photos ?? [:]
        let pose = BodyPose.allCases.first { taken[$0] == nil } ?? .front
        return BodyPhotoAddRequest(pose: pose)
    }
}
