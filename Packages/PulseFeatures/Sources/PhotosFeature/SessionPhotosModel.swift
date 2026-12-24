import Foundation
import Observation
import PulseDomain
import PulseServices

/// The state of the Photos section of a session: the photos, their thumbnails, adding and deleting. Adding blocks nothing:
/// the image processing runs in the service (off the main actor), the model only waits for its answer.
@MainActor @Observable
public final class SessionPhotosModel {
    public private(set) var photos: [SessionPhoto] = []
    public private(set) var thumbnails: [UUID: Data] = [:] {
        didSet { decoded.keep(Set(thumbnails.keys)) }
    }
    /// The decoded thumbnails, for the cells of the section; never more than the thumbnails held.
    @ObservationIgnored let decoded = DecodedPhotoCache()
    /// True while at least one add is in progress: the view shows an « en cours » cell.
    public private(set) var isAdding = false
    public private(set) var errorMessage: String?
    /// The last VoiceOver announcement (« Photo ajoutée », « Photo supprimée »); the view posts it.
    public private(set) var announcement: String?
    /// Changes with each announcement: two « Photo ajoutée » in a row are spoken twice.
    public private(set) var announcementSerial = 0

    @ObservationIgnored private let service: SessionPhotoService
    @ObservationIgnored private let sessionID: UUID
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var addsInFlight = 0
    /// True once the session is discarded without being saved (`discard`): nothing is added anymore.
    @ObservationIgnored public private(set) var isDiscarded = false

    public init(service: SessionPhotoService, sessionID: UUID, calendar: Calendar) {
        self.service = service
        self.sessionID = sessionID
        self.calendar = calendar
    }

    public var remainingSlots: Int { SessionPhotoRules.remainingSlots(current: photos.count) }
    public var canAdd: Bool { remainingSlots > 0 && !isDiscarded }

    /// Reads the photos of the session and the missing thumbnails.
    public func load() async {
        do {
            let loaded = try await service.photos(for: sessionID)
            photos = loaded
            await fetchMissingThumbnails()
            thumbnails = thumbnails.filter { entry in loaded.contains { $0.id == entry.key } }
        } catch {
            errorMessage = PhotoText.loadFailed
        }
    }

    /// Keeps the first data within the limit; beyond it, `errorMessage` says so. An unreadable image is skipped and reported.
    public func add(_ items: [Data]) async {
        await add(loading: items.map { data in { data } })
    }

    /// Like `add(_:)`, but the « en cours » state starts before the images are read: an iCloud original or the encoding
    /// of a taken photo can take seconds. Loaders beyond the limit are not called, and only one original
    /// is in memory at a time. A loader that returns `nil` counts as an unreadable image.
    public func add(loading loaders: [@Sendable () async -> Data?]) async {
        errorMessage = nil
        let kept = loaders.prefix(remainingSlots)
        var dropped = loaders.count - kept.count
        var unreadable = 0
        var failed = false
        var added = 0
        addsInFlight += 1
        isAdding = true
        for loader in kept {
            guard !isDiscarded else { break }
            do {
                let data = await loader() ?? Data()
                guard !isDiscarded else { break }
                let photo = try await service.add(data, to: sessionID)
                // The session was discarded during the add: the photo that arrived too late does not stay in iCloud.
                guard !isDiscarded else {
                    try? await service.delete(photoID: photo.id)
                    break
                }
                append(photo)
                await fetchMissingThumbnails()
                added += 1
            } catch SessionPhotoError.full {
                dropped += 1
            } catch SessionPhotoError.unreadable {
                unreadable += 1
            } catch {
                failed = true
            }
        }
        addsInFlight -= 1
        isAdding = addsInFlight > 0
        guard !isDiscarded else { return }
        errorMessage = message(dropped: dropped, unreadable: unreadable, failed: failed)
        if added > 0 { announce(PhotoText.photosAdded(added)) }
    }

    /// The session was discarded without being saved: adds in progress stop, a photo that still arrives is
    /// deleted, and those already added are too (soft delete, the image is erased). Discarding already deleted
    /// them, but an add that finished during the discard could leave one, with no session, in iCloud. Idempotent.
    public func discard() async {
        isDiscarded = true
        photos = []
        thumbnails = [:]
        try? await service.deleteAll(sessionID: sessionID)
    }

    /// Deletes the photo; a slot is freed.
    public func delete(_ photoID: UUID) async {
        do {
            try await service.delete(photoID: photoID)
            photos.removeAll { $0.id == photoID }
            thumbnails[photoID] = nil
            errorMessage = nil
            announce(PhotoText.photoDeleted)
        } catch {
            errorMessage = PhotoText.deleteFailed
        }
    }

    /// The full image (JPEG) of the photo, for the viewer and sharing; `nil` if it no longer exists or cannot be read (in
    /// that case, `errorMessage` says so).
    public func image(of photoID: UUID) async -> Data? {
        do {
            return try await service.image(of: photoID)
        } catch {
            errorMessage = PhotoText.imageUnavailable
            return nil
        }
    }

    /// « Photo 2 sur 4, ajoutée à 18 h 42 ».
    public func spokenLabel(of photo: SessionPhoto) -> String {
        let index = photos.firstIndex { $0.id == photo.id } ?? 0
        return PhotoText.sessionPhotoLabel(index: index + 1, count: max(photos.count, 1), addedAt: photo.createdAt,
                                           calendar: calendar)
    }

    private func append(_ photo: SessionPhoto) {
        guard !photos.contains(where: { $0.id == photo.id }) else { return }
        photos.append(photo)
        photos.sort { $0.order < $1.order }
    }

    private func fetchMissingThumbnails() async {
        for photo in photos where thumbnails[photo.id] == nil {
            if let data = try? await service.thumbnail(of: photo.id) { thumbnails[photo.id] = data }
        }
    }

    private func announce(_ text: String) {
        announcement = text
        announcementSerial += 1
    }

    private func message(dropped: Int, unreadable: Int, failed: Bool) -> String? {
        if dropped > 0 { return PhotoText.overLimit(dropped: dropped) }
        if unreadable > 1 { return PhotoText.unreadableImages }
        if unreadable == 1 { return PhotoText.unreadableImage }
        return failed ? PhotoText.addFailed : nil
    }
}
