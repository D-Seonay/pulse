import Foundation
import PulseDomain
import SwiftData

/// Export JSON et CSV depuis le magasin, dans un dossier temporaire vidé avant chaque export et au lancement de l'app
/// (`removeLeftoverExports`). Le dossier demande la protection complète (#216) : ses fichiers, qui portent toutes les données,
/// sont chiffrés iPhone verrouillé.
public struct SwiftDataExporter: DataExporter {
    /// Les attributs du dossier d'export ; les fichiers créés dedans héritent de sa protection.
    static var directoryAttributes: [FileAttributeKey: Any] { [.protectionKey: FileProtectionType.complete] }

    /// Retire les exports laissés par une session précédente : un export partagé n'a plus à rester sur l'iPhone jusqu'au
    /// suivant. Un dossier absent n'est pas une erreur ; un échec est noté, l'export suivant videra le dossier.
    public static func removeLeftoverExports(in directory: URL = SwiftDataExporter.exportsDirectory) {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        logger.attempt("Exports précédents non retirés") { try FileManager.default.removeItem(at: directory) }
    }

    /// Au lancement, pour plusieurs dossiers (#288) : l'app y passe aussi ceux des archives de photos de corps et des GPX, qui
    /// ne dépendent pas de ce module. Seuls les fichiers et dossiers d'avant `launch` partent : le nettoyage tourne en tâche de
    /// fond, et un export commencé juste après le lancement ne doit pas perdre son fichier. Un dossier absent n'est pas une
    /// erreur ; un échec est noté, le lancement suivant réessaie.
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
    /// Le nombre d'images lues dans un même contexte SwiftData ; les tests le réduisent pour traverser plusieurs lots.
    var photoBatchSize = 8
    /// L'heure de l'export (README, métadonnées, nom du dossier) ; les tests la figent pour comparer deux archives.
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

    /// Les données du magasin, avec l'endormissement et le réveil de chaque nuit recollés sur son score. `nights` lit le cache
    /// local d'Apple Santé à chaque export : ces heures ne sont jamais enregistrées (frontière M8).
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

    /// Dossier `Pulse-AAAA-MM-JJ-csv/` avec un CSV par table, `README.txt` et les photos de séance dans `photos/`, zippé à côté.
    /// Le JSON ne contient aucune image : seule cette archive les porte.
    public func exportCSVArchive() async throws -> URL {
        let snapshot = try await loadSnapshot()
        let now = now()
        let metadata = ExportMetadata(appVersion: appVersion, contentVersion: contentVersion, locale: locale, exportedAt: now)
        var document = JSONExportWriter.document(from: snapshot, metadata: metadata, exerciseNames: exerciseNames)
        try resetDirectory()
        let stem = "Pulse-\(ExportNaming.dayStamp(now, timeZone: timeZone))-csv"
        let folder = directory.appendingPathComponent(stem, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Seules les photos dont l'image est là ont une ligne : la colonne `file` désigne toujours un fichier de l'archive.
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

    /// Copie chaque image vivante, octet pour octet, dans `photos/` ; rend le chemin écrit de chaque photo (identifiant -> chemin
    /// relatif). Deux photos d'une séance peuvent avoir le même rang le même jour (deux appareils) : la seconde reçoit les
    /// premiers caractères de son identifiant avant `.jpg`, jamais d'écrasement. Le dossier n'existe que s'il y a une image.
    /// Les images sont lues par lots de `photoBatchSize`, chaque lot dans un contexte neuf relâché à la fin du lot : les lignes
    /// lues et leurs images ne s'accumulent pas dans un même contexte, quel que soit le nombre de photos.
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

    /// Le dossier CSV du dernier export, s'il existe encore (tests et inspection).
    public func lastCSVDirectory(in directory: URL) -> URL? {
        // swiftlint:disable:next silent_try - tests et inspection : dossier absent, aucun export
        let entries = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return entries.first { $0.hasDirectoryPath && $0.lastPathComponent.hasSuffix("-csv") }
    }

    /// Vide puis recrée le dossier d'export.
    func resetDirectory() throws {
        let manager = FileManager.default
        if manager.fileExists(atPath: directory.path) {
            try manager.removeItem(at: directory)
        }
        try manager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: Self.directoryAttributes)
    }

    /// Pose la protection complète sur le fichier rendu : un fichier écrit par remplacement atomique peut ne pas hériter du
    /// dossier. Sur l'iPhone, un échec fait échouer l'export : un fichier sans protection ne sort pas. Sur le Mac, où seuls
    /// les tests tournent, le volume d'une machine de CI refuse l'attribut : il est posé au mieux.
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
