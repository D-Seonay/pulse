import Foundation
import PulseDomain

/// Body photos: the most sensitive data in the app, so no SwiftData, no iCloud, no general export (spec V2b §6).
/// Everything lives in a dedicated folder, unreadable while the iPhone is locked (`complete` protection, each file written
/// with `.completeFileProtection`) and excluded from backups. Layout: `index.json` (`[BodyPhoto]`, ISO 8601 dates),
/// `<id>.jpg` and `<id>-thumb.jpg`. The index holds the dates; file dates are only read to rebuild a damaged index (reason
/// `C617.1` declared in the app's `PrivacyInfo.xcprivacy`).
/// Call only in the foreground: a protected file cannot be read in the background while the iPhone is locked.
///
/// Two unreadable indexes are not handled the same way. An index whose bytes cannot be read (iPhone locked, `complete`
/// protection) is transient: nothing is written or swept, and everything comes back on unlock. An index whose bytes can be
/// read but not decoded is damaged: it is rebuilt from the images present, without ever deleting one.
public actor FileBodyPhotoStore: BodyPhotoStore {
    /// The index exists but its bytes cannot be read (iPhone locked): no write, otherwise the index rewritten without the
    /// existing photos would get them swept as orphans. « Tout supprimer » stays possible.
    public struct UnreadableIndexError: Error {}

    /// Prefix of the export working folders. One left by an interrupted export (app killed during the copy) is deleted by the
    /// sweep (#288): an export in progress cannot suffer from it, since it sweeps before creating its own and does not yield to
    /// the actor before having deleted it.
    private static let stagingPrefix = ".export-"
    private static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtection]
    /// The start of the name of the damaged index copies, kept next to the rebuilt index (the dates that could not be read again
    /// are not lost there). Followed by the time and an identifier: each corruption keeps its own copy.
    static let damagedIndexPrefix = "index-abime-"

    private let directory: URL
    private let calendar: Calendar
    private let now: @Sendable () -> Date
    private let fileDate: @Sendable (URL) -> Date?

    /// `calendar`, `now` and `fileDate` are only used to date the images found by the rebuild of a damaged index
    /// (`BodyPhotoIndexRepair`).
    public init(directory: URL, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() },
                fileDate: @escaping @Sendable (URL) -> Date? = FileBodyPhotoStore.fileDate) {
        self.directory = directory
        self.calendar = calendar
        self.now = now
        self.fileDate = fileDate
    }

    /// The file's creation date, else its last modification date (required-reason API `C617.1`: files in the app container).
    public static func fileDate(_ url: URL) -> Date? {
        // swiftlint:disable:next silent_try - sans date lisible, la reconstruction en pose une
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        return values?.creationDate ?? values?.contentModificationDate
    }

    public func photos() async throws -> [BodyPhoto] {
        let state = try readIndex()
        // Unreadable index (iPhone locked): nothing is returned or cleaned, otherwise a transient read failure would empty the
        // folder.
        if case .unreadable = state { return [] }
        let entries = state.entries
        let present = entries.filter { FileManager.default.fileExists(atPath: imageURL($0.id).path) }
        // A missing file (deleted by hand, partial restore) takes its entry with it: the index stays a mirror of the folder.
        if present.count != entries.count {
            try writeIndex(present)
            let kept = Set(present.map(\.id))
            for gone in entries where !kept.contains(gone.id) {
                discard(thumbnailURL(gone.id))
            }
        }
        sweepOrphans(keeping: Set(present.map(\.id)))
        return present
    }

    public func image(of photoID: UUID) async throws -> PhotoImage? {
        guard let image = logger.attempt("Photo de corps illisible", { try Data(contentsOf: imageURL(photoID)) }),
              let thumbnail = logger.attempt("Vignette illisible", { try Data(contentsOf: thumbnailURL(photoID)) }) else { return nil }
        return PhotoImage(image: image, thumbnail: thumbnail)
    }

    /// Only the thumbnail file (a few tens of KB), not the whole image (about 600 KB): the photo list reads one per photo. Same
    /// protected folder, same foreground read; `nil` if the thumbnail cannot be read.
    public func thumbnail(of photoID: UUID) async throws -> Data? {
        logger.attempt("Vignette illisible", { try Data(contentsOf: thumbnailURL(photoID)) })
    }

    public func save(_ photo: BodyPhoto, image: PhotoImage) async throws {
        var entries = try writableEntries()
        try prepareDirectory()
        let isNew = !entries.contains { $0.id == photo.id }
        do {
            try image.image.write(to: imageURL(photo.id), options: Self.writeOptions)
            try image.thumbnail.write(to: thumbnailURL(photo.id), options: Self.writeOptions)
            entries.removeAll { $0.id == photo.id }
            entries.append(photo)
            try writeIndex(entries)
        } catch {
            // A new photo that could not enter the index leaves no files without an entry.
            if isNew {
                discard(imageURL(photo.id))
                discard(thumbnailURL(photo.id))
            }
            throw error
        }
    }

    public func delete(photoID: UUID) async throws {
        // Index first: if a file deletion fails, a file without an entry remains, which `photos()` sweeps.
        let entries = try writableEntries()
        let remaining = entries.filter { $0.id != photoID }
        if remaining.count != entries.count {
            try writeIndex(remaining)
        }
        let imageError = Result { try removeIfPresent(imageURL(photoID)) }
        let thumbnailError = Result { try removeIfPresent(thumbnailURL(photoID)) }
        try imageError.get()
        try thumbnailError.get()
    }

    public func deleteAll() async throws {
        try removeIfPresent(directory)
    }

    /// `Pulse-photos-de-corps-AAAA-MM-JJ.zip` in `destination`: the images are named `AAAA-MM-JJ-face|profil|dos.jpg`
    /// (day the photo was taken, device time zone). The working folder is inside the protected folder, deleted afterwards;
    /// the archive gets full protection, and an archive from a previous export is deleted before writing.
    public func exportArchive(to destination: URL) async throws -> URL {
        let ordered = try await photos().sorted {
            ($0.takenAt, $0.createdAt, $0.id.uuidString) < ($1.takenAt, $1.createdAt, $1.id.uuidString)
        }
        try prepareDirectory()
        let stem = "Pulse-photos-de-corps"
        let staging = directory.appendingPathComponent("\(Self.stagingPrefix)\(UUID().uuidString)", isDirectory: true)
        let folder = staging.appendingPathComponent(stem, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { discard(staging) }

        var taken = Set<String>()
        for photo in ordered {
            // The archive is the only copy of the body photos: an unreadable image makes the export fail, never a partial archive.
            let data = try Data(contentsOf: imageURL(photo.id))
            let name = Self.uniqueName(for: photo, taken: taken)
            taken.insert(name)
            try data.write(to: folder.appendingPathComponent(name), options: Self.writeOptions)
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        removePreviousArchives(in: destination, stem: stem)
        let archive = destination.appendingPathComponent("\(stem)-\(ExportNaming.dayStamp(Date(), timeZone: .current)).zip")
        try ZipArchiver.zip(directory: folder, to: archive)
        try protect(archive)
        return archive
    }

    /// The archive gets full protection. On the iPhone, a failure makes the export fail: an unprotected archive does not leave.
    /// On the Mac, where only the tests run, a CI machine's volume does not know file protection and refuses the attribute: it is
    /// set on a best-effort basis.
    private func protect(_ archive: URL) throws {
        let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
        #if os(iOS)
        try FileManager.default.setAttributes(attributes, ofItemAtPath: archive.path)
        #else
        // swiftlint:disable:next silent_try - Mac (tests) : protection posée au mieux, documenté
        try? FileManager.default.setAttributes(attributes, ofItemAtPath: archive.path)
        #endif
    }

    private func removePreviousArchives(in destination: URL, stem: String) {
        // swiftlint:disable:next silent_try - dossier de destination vide ou absent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: destination.path)) ?? []
        for name in names where name.hasPrefix("\(stem)-") && name.hasSuffix(".zip") {
            discard(destination.appendingPathComponent(name))
        }
    }

    // MARK: - Export names

    /// `AAAA-MM-JJ-face.jpg`; a second photo of the same day and the same pose gets `-2`, then `-3`...
    private static func uniqueName(for photo: BodyPhoto, taken: Set<String>) -> String {
        let stem = "\(ExportNaming.dayStamp(photo.takenAt, timeZone: .current))-\(poseWord(photo.pose))"
        var name = "\(stem).jpg"
        var copy = 2
        while taken.contains(name) {
            name = "\(stem)-\(copy).jpg"
            copy += 1
        }
        return name
    }

    private static func poseWord(_ pose: BodyPose) -> String {
        switch pose {
        case .front: "face"
        case .side: "profil"
        case .back: "dos"
        }
    }

    // MARK: - Files

    private var indexURL: URL { directory.appendingPathComponent("index.json") }
    private func imageURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).jpg") }
    private func thumbnailURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString)-thumb.jpg") }

    /// Creates the protected folder if it is missing, and sets the backup exclusion on every call: a folder created by another
    /// path (restore, old version) gets it too.
    private func prepareDirectory() throws {
        if !FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.complete])
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = directory
        try url.setResourceValues(values)
    }

    private enum IndexState {
        case absent
        case decoded([BodyPhoto])
        case unreadable

        /// A missing or unreadable index has no entries; writes refuse the unreadable index (`writableEntries`).
        var entries: [BodyPhoto] {
            if case .decoded(let entries) = self { entries } else { [] }
        }
    }

    /// The index entries before a write; throws `UnreadableIndexError` if the index exists but cannot be read.
    private func writableEntries() throws -> [BodyPhoto] {
        let state = try readIndex()
        if case .unreadable = state { throw UnreadableIndexError() }
        return state.entries
    }

    /// Unreadable bytes: `unreadable` (transient). Bytes read but not decodable: the index is rebuilt and rewritten.
    private func readIndex() throws -> IndexState {
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return .absent }
        guard let data = logger.attempt("Index des photos illisible", { try Data(contentsOf: indexURL) }) else { return .unreadable }
        if let entries = logger.attempt("Index des photos abîmé", { try Self.decoder.decode([BodyPhoto].self, from: data) }) {
            return .decoded(entries)
        }
        return .decoded(try rebuildIndex(from: data))
    }

    // MARK: - Rebuilding a damaged index

    /// One index element read alone: a damaged entry does not take the others with it.
    private struct SalvagedEntry: Decodable {
        let photo: BodyPhoto?

        init(from decoder: any Decoder) throws {
            // swiftlint:disable:next silent_try - une entrée abîmée est passée, les autres sont gardées (documenté)
            photo = try? BodyPhoto(from: decoder)
        }
    }

    /// Keeps a copy of the damaged index, takes back the entries still readable, then adds an entry for each image that has none
    /// left, dated and posed by `BodyPhotoIndexRepair` so it stays visible, deletable and exported. No image is deleted; a
    /// missing thumbnail is replaced by a copy of the image.
    /// If the copy cannot be written, the rebuild is abandoned and the error propagates: the damaged index is never overwritten
    /// without a copy.
    private func rebuildIndex(from damaged: Data) throws -> [BodyPhoto] {
        let name = "\(Self.damagedIndexPrefix)\(Int(now().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).json"
        try damaged.write(to: directory.appendingPathComponent(name), options: [.withoutOverwriting, .completeFileProtection])
        var entries: [BodyPhoto] = []
        // swiftlint:disable:next silent_try - reprise au mieux d'un index déjà signalé abîmé
        let salvaged = (try? Self.decoder.decode([SalvagedEntry].self, from: damaged))?.compactMap(\.photo) ?? []
        for photo in salvaged where !entries.contains(where: { $0.id == photo.id }) {
            entries.append(photo)
        }
        let known = Set(entries.map(\.id))
        // swiftlint:disable:next silent_try - dossier absent avant la première photo
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let unindexed = names.compactMap { name -> UUID? in
            guard name.hasSuffix(".jpg"), !name.hasSuffix("-thumb.jpg") else { return nil }
            return UUID(uuidString: String(name.dropLast(".jpg".count)))
        }
        .filter { !known.contains($0) }
        let images = unindexed.map { BodyPhotoIndexRepair.Image(id: $0, fileDate: fileDate(imageURL($0))) }
        entries += BodyPhotoIndexRepair.entries(for: images, existing: entries, now: now(), calendar: calendar)
        for photo in entries where !FileManager.default.fileExists(atPath: thumbnailURL(photo.id).path) {
            do {
                try FileManager.default.copyItem(at: imageURL(photo.id), to: thumbnailURL(photo.id))
            } catch {
                logger.failure("Vignette de remplacement non copiée", error)
            }
        }
        try writeIndex(entries)
        return entries
    }

    /// Deletes the `<id>.jpg` and `<id>-thumb.jpg` whose identifier is not in the index, and the `.export-*` working folders of
    /// an interrupted export (#288). Only when the index was read (or does not exist): never after a read failure. Other files
    /// and folders are left alone.
    private func sweepOrphans(keeping kept: Set<UUID>) {
        // swiftlint:disable:next silent_try - dossier absent avant la première photo
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name.hasPrefix(Self.stagingPrefix) {
            discard(directory.appendingPathComponent(name, isDirectory: true))
        }
        for name in names where name.hasSuffix(".jpg") {
            var stem = String(name.dropLast(".jpg".count))
            if stem.hasSuffix("-thumb") { stem = String(stem.dropLast("-thumb".count)) }
            guard let id = UUID(uuidString: stem), !kept.contains(id) else { continue }
            discard(directory.appendingPathComponent(name))
        }
    }

    private func writeIndex(_ entries: [BodyPhoto]) throws {
        try prepareDirectory()
        try Self.encoder.encode(entries).write(to: indexURL, options: Self.writeOptions)
    }

    /// A best-effort cleanup: the failure is logged, nothing else (a file left behind is swept on the next pass).
    private func discard(_ url: URL) {
        do {
            try removeIfPresent(url)
        } catch {
            logger.failure("Fichier de photo non supprimé", error)
        }
    }

    private func removeIfPresent(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
