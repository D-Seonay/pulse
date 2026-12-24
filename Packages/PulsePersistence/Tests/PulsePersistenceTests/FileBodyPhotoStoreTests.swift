import Foundation
import PulseDomain
@testable import PulsePersistence
import Testing

/// UTC noon of the given day: the same local day in every time zone, whatever the time zone of the test machine.
private func noonUTC(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Fixed.t0
}

private func bodyPhoto(_ pose: BodyPose = .front, takenAt: Date = noonUTC(2026, 8, 1)) -> BodyPhoto {
    BodyPhoto(id: UUID(), pose: pose, takenAt: takenAt, createdAt: Fixed.t0)
}

private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("pulse-body-\(UUID().uuidString)", isDirectory: true)
}

private func files(in directory: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
}

/// Makes the index unreadable the way the `complete` protection does when the iPhone is locked: the bytes can no longer be read.
private func lockIndex(in directory: URL) throws {
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: directory.appendingPathComponent("index.json").path)
}

private func unlockIndex(in directory: URL) throws {
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: directory.appendingPathComponent("index.json").path)
}

private func indexEntries(in directory: URL) throws -> [BodyPhoto] {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode([BodyPhoto].self, from: Data(contentsOf: directory.appendingPathComponent("index.json")))
}

@Suite struct FileBodyPhotoStoreTests {
    @Test func savedPhotoIsReadBack() async throws {
        let store = FileBodyPhotoStore(directory: temporaryDirectory())
        let photo = bodyPhoto(.side)
        let image = Sample.photoImage(seed: 7)
        try await store.save(photo, image: image)
        #expect(try await store.photos() == [photo])
        #expect(try await store.image(of: photo.id) == image)
    }

    /// The thumbnail is read alone: the full image is not opened (here, it does not even exist anymore).
    @Test func thumbnailIsReadWithoutTheFullImage() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        let photo = bodyPhoto(.front)
        let image = Sample.photoImage(seed: 3)
        try await store.save(photo, image: image)
        #expect(try await store.thumbnail(of: photo.id) == image.thumbnail)

        try FileManager.default.removeItem(at: directory.appendingPathComponent("\(photo.id.uuidString).jpg"))
        #expect(try await store.thumbnail(of: photo.id) == image.thumbnail)
        #expect(try await store.thumbnail(of: UUID()) == nil, "Une photo inconnue n'a pas de vignette")
    }

    @Test func saveWithSameIDReplaces() async throws {
        let store = FileBodyPhotoStore(directory: temporaryDirectory())
        let photo = bodyPhoto(.front)
        try await store.save(photo, image: Sample.photoImage(seed: 1))
        var moved = photo
        moved.pose = .back
        let newImage = Sample.photoImage(seed: 2)
        try await store.save(moved, image: newImage)
        #expect(try await store.photos() == [moved])
        #expect(try await store.image(of: photo.id) == newImage)
    }

    @Test func deleteRemovesFilesAndEntry() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        let kept = bodyPhoto(.front)
        let removed = bodyPhoto(.back)
        try await store.save(kept, image: Sample.photoImage(seed: 1))
        try await store.save(removed, image: Sample.photoImage(seed: 2))
        try await store.delete(photoID: removed.id)
        let remaining = files(in: directory)
        #expect(!remaining.contains("\(removed.id.uuidString).jpg") && !remaining.contains("\(removed.id.uuidString)-thumb.jpg"))
        #expect(try indexEntries(in: directory) == [kept])
        #expect(try await store.image(of: removed.id) == nil)
        try await store.delete(photoID: UUID())   // une photo inconnue n'est pas une erreur
    }

    @Test func deleteAllRemovesTheDirectory() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        try await store.save(bodyPhoto(), image: Sample.photoImage(seed: 1))
        try await store.deleteAll()
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        #expect(try await store.photos().isEmpty)
        try await store.deleteAll()   // déjà vide : rien à faire
        try await store.save(bodyPhoto(), image: Sample.photoImage(seed: 2))   // le dossier se recrée
        #expect(try await store.photos().count == 1)
    }

    @Test func directoryIsExcludedFromBackup() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        try await store.save(bodyPhoto(), image: Sample.photoImage(seed: 1))
        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        try await store.deleteAll()
        try await store.save(bodyPhoto(), image: Sample.photoImage(seed: 1))
        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    /// A folder created by another path (restore, old version) gets the exclusion on the first save.
    @Test func existingDirectoryIsExcludedFromBackupOnSave() async throws {
        let directory = temporaryDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == false)
        try await FileBodyPhotoStore(directory: directory).save(bodyPhoto(), image: Sample.photoImage(seed: 1))
        var fresh = directory
        fresh.removeAllCachedResourceValues()
        #expect(try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func missingFileDropsItsIndexEntry() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        let kept = bodyPhoto(.front)
        let lost = bodyPhoto(.side)
        try await store.save(kept, image: Sample.photoImage(seed: 1))
        try await store.save(lost, image: Sample.photoImage(seed: 2))
        try FileManager.default.removeItem(at: directory.appendingPathComponent("\(lost.id.uuidString).jpg"))
        #expect(try await store.photos() == [kept])
        #expect(try indexEntries(in: directory) == [kept])
    }

    @Test func pruningAnEntryAlsoRemovesItsThumbnail() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        let lost = bodyPhoto(.side)
        try await store.save(lost, image: Sample.photoImage(seed: 2))
        try FileManager.default.removeItem(at: directory.appendingPathComponent("\(lost.id.uuidString).jpg"))
        #expect(try await store.photos().isEmpty)
        #expect(!files(in: directory).contains("\(lost.id.uuidString)-thumb.jpg"))
    }

    @Test func orphanFilesAreRemoved() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        let kept = bodyPhoto(.front)
        try await store.save(kept, image: Sample.photoImage(seed: 1))
        // Files with no index entry (write failure, interrupted deletion) and a foreign file.
        let orphan = UUID()
        try Data([1]).write(to: directory.appendingPathComponent("\(orphan.uuidString).jpg"))
        try Data([2]).write(to: directory.appendingPathComponent("\(orphan.uuidString)-thumb.jpg"))
        try Data([3]).write(to: directory.appendingPathComponent("notes.txt"))
        #expect(try await store.photos() == [kept])
        let expected = ["\(kept.id.uuidString)-thumb.jpg", "\(kept.id.uuidString).jpg", "index.json", "notes.txt"]
        #expect(files(in: directory) == expected.sorted())
    }

    /// An interrupted export (app killed during the copy) leaves its `.export-<uuid>` working folder, with full-resolution
    /// copies: the next sweep deletes it (#288). The other folders stay.
    @Test func interruptedExportFoldersAreSwept() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        let kept = bodyPhoto(.front)
        try await store.save(kept, image: Sample.photoImage(seed: 1))
        let staging = directory.appendingPathComponent(".export-\(UUID().uuidString)/Pulse-photos-de-corps", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Data([1]).write(to: staging.appendingPathComponent("2026-08-01-face.jpg"))
        let other = directory.appendingPathComponent("autre", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        #expect(try await store.photos() == [kept])
        #expect(!files(in: directory).contains { $0.hasPrefix(".export-") })
        #expect(files(in: directory).contains("autre"))
    }

    /// Unreadable index (iPhone locked): nothing is swept, not even a working folder.
    @Test func interruptedExportFoldersStayWhileTheIndexIsUnreadable() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        try await store.save(bodyPhoto(.front), image: Sample.photoImage(seed: 1))
        let staging = directory.appendingPathComponent(".export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try lockIndex(in: directory)
        defer { try? unlockIndex(in: directory) }
        #expect(try await store.photos().isEmpty)
        #expect(files(in: directory).contains(staging.lastPathComponent))
    }

    @Test func unreadableIndexRefusesWritesAndKeepsEveryPhoto() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        let old = bodyPhoto(.front)
        try await store.save(old, image: Sample.photoImage(seed: 1))
        try lockIndex(in: directory)
        // Unreadable index (iPhone locked): nothing is swept or rebuilt, the files stay there.
        #expect(try await store.photos().isEmpty)
        #expect(files(in: directory).contains("\(old.id.uuidString).jpg"))
        // A `save` or a `delete` would rewrite the index without the old photo, which the next sweep would erase: they fail.
        let fresh = bodyPhoto(.back)
        await #expect(throws: (any Error).self) { try await store.save(fresh, image: Sample.photoImage(seed: 2)) }
        await #expect(throws: (any Error).self) { try await store.delete(photoID: old.id) }
        #expect(try await store.photos().isEmpty)
        let remaining = files(in: directory)
        #expect(remaining.contains("\(old.id.uuidString).jpg") && remaining.contains("\(old.id.uuidString)-thumb.jpg"))
        #expect(!remaining.contains { $0.hasPrefix(fresh.id.uuidString) })
        #expect(!remaining.contains { $0.hasPrefix(FileBodyPhotoStore.damagedIndexPrefix) })
        // With the index readable again (iPhone unlocked), the old photo comes back intact.
        try unlockIndex(in: directory)
        #expect(try await store.photos() == [old])
        #expect(try await store.image(of: old.id) == Sample.photoImage(seed: 1))
    }

    @Test func unreadableIndexWithoutPhotosStillRefusesASave() async throws {
        let directory = temporaryDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try "[]".write(to: directory.appendingPathComponent("index.json"), atomically: true, encoding: .utf8)
        try lockIndex(in: directory)
        let store = FileBodyPhotoStore(directory: directory)
        #expect(try await store.photos().isEmpty)
        await #expect(throws: (any Error).self) { try await store.save(bodyPhoto(), image: Sample.photoImage(seed: 3)) }
        // « Tout supprimer » stays possible: the folder starts from zero.
        try await store.deleteAll()
        let photo = bodyPhoto()
        try await store.save(photo, image: Sample.photoImage(seed: 3))
        #expect(try await store.photos() == [photo])
    }

    @Test func exportArchiveNamesFilesByDayAndPose() async throws {
        let store = FileBodyPhotoStore(directory: temporaryDirectory())
        try await store.save(bodyPhoto(.front, takenAt: noonUTC(2026, 8, 1)), image: Sample.photoImage(seed: 1))
        try await store.save(bodyPhoto(.back, takenAt: noonUTC(2026, 10, 28)), image: Sample.photoImage(seed: 2))
        try await store.save(bodyPhoto(.side, takenAt: noonUTC(2026, 10, 28)), image: Sample.photoImage(seed: 3))
        try await store.save(bodyPhoto(.back, takenAt: noonUTC(2026, 10, 28)), image: Sample.photoImage(seed: 4))
        let output = temporaryDirectory()
        let archive = try await store.exportArchive(to: output)
        defer { try? FileManager.default.removeItem(at: output) }
        #expect(archive.deletingLastPathComponent().standardizedFileURL == output.standardizedFileURL)
        #expect(archive.lastPathComponent.hasPrefix("Pulse-photos-de-corps-") && archive.pathExtension == "zip")
        #expect(try !Data(contentsOf: archive).isEmpty)
        #if os(macOS)
        // `Process` does not exist on iOS: the archive content is checked with `swift test`, on the Mac.
        let names = try unzippedFileNames(archive)
        #expect(names.contains("2026-08-01-face.jpg") && names.contains("2026-10-28-dos.jpg"))
        #expect(names.contains("2026-10-28-profil.jpg") && names.contains("2026-10-28-dos-2.jpg"))
        #expect(names.count == 4)
        #endif
    }

    @Test func exportArchiveLeavesNoStagingFolder() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        try await store.save(bodyPhoto(), image: Sample.photoImage(seed: 1))
        let output = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: output) }
        _ = try await store.exportArchive(to: output)
        #expect(files(in: output).count == 1)
        #expect(!files(in: directory).contains { $0.hasPrefix(".export-") })
        #expect(try await store.photos().count == 1)   // le balayage ne touche pas aux dossiers de travail
    }

    /// The archive is the only copy of the body photos: an unreadable image makes the export fail rather than produce a partial one.
    @Test func exportArchiveFailsOnAnUnreadableImage() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory)
        let readable = bodyPhoto(.front)
        let broken = bodyPhoto(.back)
        try await store.save(readable, image: Sample.photoImage(seed: 1))
        try await store.save(broken, image: Sample.photoImage(seed: 2))
        // A folder in place of the image: the file « existe » (the entry stays in the index) but cannot be read.
        let brokenURL = directory.appendingPathComponent("\(broken.id.uuidString).jpg")
        try FileManager.default.removeItem(at: brokenURL)
        try FileManager.default.createDirectory(at: brokenURL, withIntermediateDirectories: false)
        let output = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: output) }
        await #expect(throws: (any Error).self) { _ = try await store.exportArchive(to: output) }
        #expect(!files(in: output).contains { $0.hasSuffix(".zip") })
        #expect(!files(in: directory).contains { $0.hasPrefix(".export-") })
    }

    @Test func exportArchiveReplacesAnEarlierArchive() async throws {
        let store = FileBodyPhotoStore(directory: temporaryDirectory())
        try await store.save(bodyPhoto(), image: Sample.photoImage(seed: 1))
        let output = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: output) }
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        // An archive from another day, and an unrelated file.
        try Data([1]).write(to: output.appendingPathComponent("Pulse-photos-de-corps-2026-01-01.zip"))
        try Data([2]).write(to: output.appendingPathComponent("Pulse-2026-01-01.json"))
        let archive = try await store.exportArchive(to: output)
        #expect(files(in: output).sorted() == ["Pulse-2026-01-01.json", archive.lastPathComponent].sorted())
        let second = try await store.exportArchive(to: output)
        #expect(second == archive && files(in: output).count == 2)
    }

    #if os(macOS)
    /// Unzips with `ditto` and returns the names of the files in the archive.
    private func unzippedFileNames(_ archive: URL) throws -> [String] {
        let target = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: target) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", archive.path, target.path]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        let enumerator = FileManager.default.enumerator(at: target, includingPropertiesForKeys: [.isRegularFileKey])
        return (enumerator?.allObjects as? [URL] ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .map(\.lastPathComponent)
    }
    #endif
}

/// Boundary test (spec §8): nothing from a body photo goes into the general export.
@Test func generalExportHasNoBodyPhoto() async throws {
    let store = FileBodyPhotoStore(directory: temporaryDirectory())
    let photo = bodyPhoto(.front)
    let image = PhotoImage(image: Data(repeating: 0xC8, count: 4_096) + Data([0xFF, 0xD9]), thumbnail: Data(repeating: 0xC9, count: 256))
    try await store.save(photo, image: image)

    let box = try ModelContainerBox()
    try await SampleDataSeeder(container: box.container, calendar: Fixed.calendar).seed(now: Fixed.t0)
    try await SwiftDataSessionPhotoRepository(modelContainer: box.container)
        .add(Sample.sessionPhoto(sessionID: try await Sample.savedSession(in: box), order: 0), image: Sample.photoImage(seed: 1))
    // One folder per export: each export empties its own before writing.
    let jsonOutput = temporaryDirectory()
    let csvOutput = temporaryDirectory()
    defer {
        try? FileManager.default.removeItem(at: jsonOutput)
        try? FileManager.default.removeItem(at: csvOutput)
    }
    func exporter(_ directory: URL) -> SwiftDataExporter {
        SwiftDataExporter(container: box.container, appVersion: "1.0 (1)", contentVersion: "1.0.0",
                          exerciseNames: { _ in nil }, directory: directory, timeZone: Fixed.calendar.timeZone)
    }
    _ = try await exporter(jsonOutput).exportJSON()
    _ = try await exporter(csvOutput).exportCSVArchive()

    let forbidden = [photo.id.uuidString, photo.id.uuidString.lowercased(), "-thumb.jpg", "index.json", "Pulse-photos-de-corps"]
    var scanned = 0
    for output in [jsonOutput, csvOutput] {
        let enumerator = try #require(FileManager.default.enumerator(at: output, includingPropertiesForKeys: [.isRegularFileKey]))
        let exported = (enumerator.allObjects as? [URL] ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
        for url in exported {
            scanned += 1
            let name = url.path.replacingOccurrences(of: output.path, with: "")
            #expect(!forbidden.contains { name.contains($0) }, "nom de fichier : \(name)")
            let data = try Data(contentsOf: url)
            #expect(data.range(of: image.image) == nil && data.range(of: image.thumbnail) == nil, "octets de l'image : \(name)")
            let text = String(bytes: data, encoding: .utf8) ?? ""
            #expect(!forbidden.contains { text.contains($0) }, "contenu : \(name)")
        }
    }
    #expect(scanned >= 4, "le test doit avoir lu des fichiers : JSON, CSV, photos de séance et archive")
}
