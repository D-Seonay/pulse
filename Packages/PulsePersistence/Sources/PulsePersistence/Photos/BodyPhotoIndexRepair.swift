import Foundation
import PulseDomain

/// Entries for body images found without a readable entry when the damaged index is rebuilt. Their pose is lost; their date
/// is lost too, except the file's. The goal: every image stays visible in the timeline (one photo per pose and per day) and no
/// replacement can target an image the user does not see.
enum BodyPhotoIndexRepair {
    /// A recovered image: its identifier and its file date (creation, else modification), if it can be read.
    struct Image: Equatable {
        var id: UUID
        var fileDate: Date?
    }

    /// - A dated image keeps its file date (the day it was saved) and takes the first pose still free that day, in the order
    ///   front, side, back, starting from the oldest: the usual order of a shoot. As a last resort, a day that already has its
    ///   three poses gives it front, side, back in turn; the timeline may then hide one, which the export and « Tout supprimer »
    ///   keep.
    /// - An image without a readable date gets a day of its own, going back from the day before the rebuild and skipping the days
    ///   that already have a photo: it shares neither its day nor its pose with any other.
    static func entries(for images: [Image], existing: [BodyPhoto], now: Date, calendar: Calendar) -> [BodyPhoto] {
        var photos = existing
        var added: [BodyPhoto] = []
        let dated = images.compactMap { image in image.fileDate.map { (id: image.id, date: $0) } }
            .sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
        for image in dated {
            let taken = photos.filter { calendar.isDate($0.takenAt, inSameDayAs: image.date) }.map(\.pose)
            let pose = BodyPose.allCases.first { !taken.contains($0) }
                ?? BodyPose.allCases[taken.count % BodyPose.allCases.count]
            let photo = BodyPhoto(id: image.id, pose: pose, takenAt: image.date, createdAt: image.date)
            photos.append(photo)
            added.append(photo)
        }
        let undated = images.filter { $0.fileDate == nil }.sorted { $0.id.uuidString < $1.id.uuidString }
        var day = calendar.startOfDay(for: now)
        for image in undated {
            repeat {
                day = calendar.date(byAdding: .day, value: -1, to: day) ?? day.addingTimeInterval(-86_400)
            } while photos.contains { calendar.isDate($0.takenAt, inSameDayAs: day) }
            let noon = calendar.date(byAdding: .hour, value: 12, to: day) ?? day
            let photo = BodyPhoto(id: image.id, pose: .front, takenAt: noon, createdAt: now)
            photos.append(photo)
            added.append(photo)
        }
        return added
    }
}
