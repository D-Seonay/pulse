import Foundation
import PulseDomain

/// Body photos: image processing, one photo per pose and local day, weight change, export. An actor: image processing runs on its
/// executor, never on the main actor. Foreground only (spec §6.4): no background code calls it.
public actor BodyPhotoService {
    private let store: any BodyPhotoStore
    private let measurements: any BodyMeasurementRepository
    private let calendar: Calendar
    private let timeZone: TimeZone
    private let now: @Sendable () -> Date
    /// The export archive folder: `exportDirectory` in the app, a folder of its own for each test (tests run in parallel, and one
    /// would delete another's folder while it writes).
    private let archiveDirectory: URL
    /// Saves and deletions run one after the other: « enregistrer, puis supprimer la photo remplacée » is released at each `await`.
    private let queue = SerialTaskQueue()

    public init(store: any BodyPhotoStore, measurements: any BodyMeasurementRepository, calendar: Calendar,
                timeZone: TimeZone = .current, exportDirectory: URL = BodyPhotoService.exportDirectory,
                now: @escaping @Sendable () -> Date) {
        self.store = store
        self.measurements = measurements
        self.calendar = calendar
        self.timeZone = timeZone
        archiveDirectory = exportDirectory
        self.now = now
    }

    /// The app's export archive folder, in the temporary files. The eraser deletes it too.
    public static var exportDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("PulseBodyPhotoExport", isDirectory: true)
    }

    /// The days photos were taken, most recent first, with their photos by pose.
    public func days() async throws -> [BodyPhotoDay] {
        BodyPhotoTimeline.days(try await store.photos(), calendar: calendar)
    }

    public func photos() async throws -> [BodyPhoto] {
        try await store.photos()
    }

    /// The photo's thumbnail (JPEG), read alone, without the full image; `nil` if it does not exist.
    public func thumbnail(of photoID: UUID) async throws -> Data? {
        try await store.thumbnail(of: photoID)
    }

    /// The photo's image (JPEG); `nil` if it does not exist.
    public func image(of photoID: UUID) async throws -> Data? {
        try await store.image(of: photoID)?.image
    }

    /// Straightens, shrinks and cleans the image; `capturedAt` suggests the capture date (today if `nil`, at the caller's choice).
    public func process(_ data: Data) async throws -> ProcessedPhoto {
        try PhotoProcessor.process(data, timeZone: timeZone)
    }

    /// The photo of this pose taken that day, if there is one: the one the screen offers to replace.
    public func existing(pose: BodyPose, on date: Date) async throws -> BodyPhoto? {
        BodyPhotoTimeline.existing(pose: pose, on: date, in: try await store.photos(), calendar: calendar)
    }

    /// Saves the photo, then deletes `replacing`, the only photo whose replacement the caller confirmed. No other one is ever
    /// deleted, even with the same pose and the same day: the timeline shows only one per slot, and deleting the whole slot would
    /// remove photos the user has not seen (body photos with no other copy).
    public func save(_ processed: ProcessedPhoto, pose: BodyPose, takenAt: Date, replacing: UUID? = nil) async throws -> BodyPhoto {
        try await queue.run { try await self.replacingSave(processed, pose: pose, takenAt: takenAt, replacing: replacing) }
    }

    /// The new photo first: a write that fails (disk full, file protection) must not take the old one with it. The two briefly
    /// share the slot, and the list shows the most recent (`BodyPhotoTimeline`). An old one that fails to delete stays as an
    /// extra, without failing the add that was already written.
    private func replacingSave(_ processed: ProcessedPhoto, pose: BodyPose, takenAt: Date,
                               replacing: UUID?) async throws -> BodyPhoto {
        let photo = BodyPhoto(id: UUID(), pose: pose, takenAt: takenAt, createdAt: now())
        try await store.save(photo, image: processed.image)
        if let replacing, replacing != photo.id {
            do {
                try await store.delete(photoID: replacing)
            } catch {
                logger.failure("Ancienne photo de corps non supprimée", error)
            }
        }
        return photo
    }

    public func delete(photoID: UUID) async throws {
        try await queue.run { try await self.store.delete(photoID: photoID) }
    }

    public func deleteAll() async throws {
        try await queue.run { try await self.store.deleteAll() }
    }

    /// Writes the archive in the export folder (the repository protects the zip and removes previous archives). The screen offers
    /// it to the Files picker, then calls `discardExport`.
    public func exportArchive() async throws -> URL {
        try await store.exportArchive(to: archiveDirectory)
    }

    /// Deletes the archive folder. Best effort: a missing or already emptied folder is not an error.
    public func discardExport() async {
        try? FileManager.default.removeItem(at: archiveDirectory)
    }

    /// Weight trend change between two dates, across all weigh-in sources, or `nil` if either has no trend. The weigh-ins read
    /// start 14 days before the first date (a day's trend averages the 7 days ending on it, and the last usable trend point can
    /// be 6 days older than the date) and end at the end of the second date's day.
    public func weightChange(from: Date, to: Date) async throws -> Double? {
        try await weightSpan(from: from, to: to)?.change
    }

    /// The trend weight on both dates (same reading window as `weightChange`), or `nil` if either has no trend.
    public func weightSpan(from: Date, to: Date) async throws -> BodyWeightSpan? {
        let start = calendar.date(byAdding: .day, value: -2 * WeightTrend.window, to: calendar.startOfDay(for: from)) ?? from
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)) ?? to
        let trend = WeightTrend.make(measurements: try await measurements.measurements(from: start, to: end), now: now(),
                                     calendar: calendar)
        return BodyPhotoTimeline.weightSpan(trend: trend, from: from, to: to, calendar: calendar)
    }
}
