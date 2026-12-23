import Foundation
import PulseDomain
import SwiftData

/// JSON and CSV export from the store, in a temporary folder emptied before each export and at app launch
/// (`removeLeftoverExports`). The folder asks for complete protection (#216): its files, which carry all the data,
/// are encrypted while the iPhone is locked.
public struct SwiftDataExporter: DataExporter {
    /// The attributes of the export folder; the files created in it inherit its protection.
    static var directoryAttributes: [FileAttributeKey: Any] { [.protectionKey: FileProtectionType.complete] }

    /// Removes the exports left by a previous session: a shared export no longer needs to stay on the iPhone until the
    /// next one. A missing folder is not an error; a failure is logged, the next export will empty the folder.
    public static func removeLeftoverExports(in directory: URL = SwiftDataExporter.exportsDirectory) {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        logger.attempt("Exports précédents non retirés") { try FileManager.default.removeItem(at: directory) }
    }

    /// At launch, for several folders (#288): the app also passes those of the body photo archives and GPX files, which
    /// do not depend on this module. Only the files and folders from before `launch` go: the cleanup runs in the
    /// background, and an export started just after launch must not lose its file. A missing folder is not an
    /// error; a failure is logged, the next launch retries.
    public static func removeLeftoverExports(in directories: [URL], before launch: Date) {
        let keys: Set<URLResourceKey> = [.creationDateKey, .contentModificationDateKey]
        for directory in directories {
            // swiftlint:disable:next silent_try - dossier absent : rien à retirer
            guard let entries = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))
            else { continue }
            for entry in entries {
                // swiftlint:disable:next silent_try - sans date lisible, l'entrée reste : l'export suivant videra le dossier
                guard let values = try? entry.resourceValues(forKeys: keys) else { continue }
                let latest = [values.creationDate, values.contentModificationDate].compactMap { $0 }.max()
                guard let latest, latest < launch else { continue }
                logger.attempt("Export précédent non retiré") { try FileManager.default.removeItem(at: entry) }
            }
        }
    }

    public static var exportsDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("PulseExports", isDirectory: true)
    }

    private let container: ModelContainer
    private let appVersion: String
    private let contentVersion: String
    private let exerciseNames: @Sendable (String) -> String?
    private let directory: URL
    private let timeZone: TimeZone
    private let locale: String
    private let nights: @Sendable () async -> [NightSleep]
    /// The number of images read in a single SwiftData context; the tests lower it to go through several batches.
    var photoBatchSize = 8
    /// The export time (README, metadata, folder name); the tests freeze it to compare two archives.
    var now: @Sendable () -> Date = { Date() }

    public init(container: ModelContainer, appVersion: String, contentVersion: String,
                exerciseNames: @Sendable @escaping (String) -> String?, directory: URL = SwiftDataExporter.exportsDirectory,
                timeZone: TimeZone = .current, locale: String = Locale.current.identifier,
                nights: @Sendable @escaping () async -> [NightSleep] = { [] }) {
        self.container = container
        self.appVersion = appVersion
        self.contentVersion = contentVersion
        self.exerciseNames = exerciseNames
        self.directory = directory
        self.timeZone = timeZone
        self.locale = locale
        self.nights = nights
    }

    /// The store data, with the fall-asleep and wake-up times of each night glued back onto its score. `nights` reads the local
    /// Apple Health cache on each export: these times are never saved (M8 boundary).
    private func loadSnapshot() async throws -> ExportSnapshot {
        var snapshot = try await ExportSnapshotLoader(modelContainer: container).snapshot()
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        snapshot.dailyRecoveries = NightTimesJoin.fill(snapshot.dailyRecoveries, keys: snapshot.dailyRecoveryKeys,
                                                       with: await nights(), calendar: calendar)
        return snapshot
    }

    public func exportJSON() async throws -> URL {
        let snapshot = try await loadSnapshot()
        let now = now()
        let metadata = ExportMetadata(appVersion: appVersion, contentVersion: contentVersion, locale: locale, exportedAt: now)
        let document = JSONExportWriter.document(from: snapshot, metadata: metadata, exerciseNames: exerciseNames)
        try resetDirectory()
        return try protect(JSONExportWriter.write(document, to: directory, date: now, timeZone: timeZone))
    }

    /// Folder `Pulse-AAAA-MM-JJ-csv/` with one CSV per table, `README.txt` and the session photos in `photos/`, zipped next to it.
    /// The JSON holds no image: only this archive carries them.
    public func exportCSVArchive() async throws -> URL {
        let snapshot = try await loadSnapshot()
        let now = now()
        let metadata = ExportMetadata(appVersion: appVersion, contentVersion: contentVersion, locale: locale, exportedAt: now)
        var document = JSONExportWriter.document(from: snapshot, metadata: metadata, exerciseNames: exerciseNames)
        try resetDirectory()
        let stem = "Pulse-\(ExportNaming.dayStamp(now, timeZone: timeZone))-csv"
        let folder = directory.appendingPathComponent(stem, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Only the photos whose image is there get a row: the `file` column always points to a file of the archive.
        let photoFiles = try await writePhotos(document.sessionPhotos, to: folder)
        document.sessionPhotos = document.sessionPhotos.filter { photoFiles[$0.id] != nil }
        for (table, csv) in CSVTables.tables(from: document, timeZone: timeZone, photoFiles: photoFiles) {
            try CSVWriter.file(header: csv.header, rows: csv.rows)
                .write(to: folder.appendingPathComponent(table.fileName + ".csv"), atomically: true, encoding: .utf8)
        }
        try CSVTables.readme(for: document).write(to: folder.appendingPathComponent("README.txt"), atomically: true, encoding: .utf8)
        let zip = directory.appendingPathComponent(stem + ".zip")
        try ZipArchiver.zip(directory: folder, to: zip)
        return try protect(zip)
    }

    /// Copies each live image, byte for byte, into `photos/`; returns the written path of each photo (identifier -> relative
    /// path). Two photos of a session can have the same rank on the same day (two devices): the second gets the first
    /// characters of its identifier before `.jpg`, never an overwrite. The folder only exists if there is an image.
    /// The images are read in batches of `photoBatchSize`, each batch in a fresh context released at the end of the batch: the rows
    /// read and their images do not pile up in one context, whatever the number of photos.
    private func writePhotos(_ photos: [SessionPhoto], to folder: URL) async throws -> [UUID: String] {
        let photosFolder = folder.appendingPathComponent("photos", isDirectory: true)
        var files: [UUID: String] = [:]
        var taken = Set<String>()
        for start in stride(from: 0, to: photos.count, by: max(1, photoBatchSize)) {
            let batch = photos[start..<min(start + max(1, photoBatchSize), photos.count)]
            let loader = ExportSnapshotLoader(modelContainer: container)
            for photo in batch {
                guard let data = try await loader.imageData(ofPhoto: photo.id) else { continue }
                let path = ExportNaming.uniquePhotoPath(photo, timeZone: timeZone, taken: taken)
                taken.insert(path)
                try FileManager.default.createDirectory(at: photosFolder, withIntermediateDirectories: true)
                try data.write(to: folder.appendingPathComponent(path), options: .atomic)
                files[photo.id] = path
            }
        }
        return files
    }

    /// The CSV folder of the last export, if it still exists (tests and inspection).
    public func lastCSVDirectory(in directory: URL) -> URL? {
        // swiftlint:disable:next silent_try - tests et inspection : dossier absent, aucun export
        let entries = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return entries.first { $0.hasDirectoryPath && $0.lastPathComponent.hasSuffix("-csv") }
    }

    /// Empties then recreates the export folder.
    func resetDirectory() throws {
        let manager = FileManager.default
        if manager.fileExists(atPath: directory.path) {
            try manager.removeItem(at: directory)
        }
        try manager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: Self.directoryAttributes)
    }

    /// Sets complete protection on the returned file: a file written by atomic replacement may not inherit it from the
    /// folder. On the iPhone, a failure fails the export: an unprotected file does not leave. On the Mac, where only
    /// the tests run, a CI machine volume refuses the attribute: it is set on a best-effort basis.
    func protect(_ file: URL) throws -> URL {
        #if os(iOS)
        try FileManager.default.setAttributes(Self.directoryAttributes, ofItemAtPath: file.path)
        #else
        // swiftlint:disable:next silent_try - Mac (tests) : protection posée au mieux, documenté
        try? FileManager.default.setAttributes(Self.directoryAttributes, ofItemAtPath: file.path)
        #endif
        return file
    }
}
