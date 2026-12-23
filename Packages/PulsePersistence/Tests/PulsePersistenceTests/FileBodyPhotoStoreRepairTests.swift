import Foundation
import PulseDomain
@testable import PulsePersistence
import Testing

/// UTC noon of the given day: the same local day in every time zone.
private func noonUTC(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Fixed.t0
}

private func bodyPhoto(_ pose: BodyPose, takenAt: Date = noonUTC(2026, 8, 1)) -> BodyPhoto {
    BodyPhoto(id: UUID(), pose: pose, takenAt: takenAt, createdAt: Fixed.t0)
}

private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("pulse-body-\(UUID().uuidString)", isDirectory: true)
}

private func files(in directory: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
}

private func indexEntries(in directory: URL) throws -> [BodyPhoto] {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode([BodyPhoto].self, from: Data(contentsOf: directory.appendingPathComponent("index.json")))
}

/// A damaged index (bytes read, invalid JSON) is rebuilt; a locked index (unreadable bytes) waits, see
/// `FileBodyPhotoStoreTests.unreadableIndexRefusesWritesAndKeepsEveryPhoto`.
/// Gives the photo image the wanted creation date: the rebuild reads it back.
private func setFileDate(_ date: Date, of id: UUID, in directory: URL) throws {
    try FileManager.default.setAttributes([.creationDate: date, .modificationDate: date],
                                          ofItemAtPath: directory.appendingPathComponent("\(id.uuidString).jpg").path)
}

private func damageIndex(in directory: URL) throws {
    try "x".write(to: directory.appendingPathComponent("index.json"), atomically: true, encoding: .utf8)
}

/// The copies of the damaged index, sorted by name.
private func damagedCopies(in directory: URL) -> [String] {
    files(in: directory).filter { $0.hasPrefix(FileBodyPhotoStore.damagedIndexPrefix) && $0.hasSuffix(".json") }
}

/// UTC noon of the given day plus `minutes` minutes.
private func utc(_ month: Int, _ day: Int, minutes: Int = 0) -> Date {
    noonUTC(2026, month, day).addingTimeInterval(TimeInterval(minutes * 60))
}

@Suite struct FileBodyPhotoStoreRepairTests {
    /// A damaged index (bytes read, invalid JSON) is rebuilt from the images, each at the date of its file: none is lost or
    /// deleted, and both adding and deleting work again.
    @Test func damagedIndexIsRebuiltFromTheImages() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory, calendar: Fixed.calendar, now: { Fixed.t0 })
        let first = bodyPhoto(.front)
        let second = bodyPhoto(.back)
        try await store.save(first, image: Sample.photoImage(seed: 1))
        try await store.save(second, image: Sample.photoImage(seed: 2))
        try setFileDate(utc(8, 1), of: first.id, in: directory)
        try setFileDate(utc(9, 1), of: second.id, in: directory)
        try damageIndex(in: directory)

        let rebuilt = try await store.photos()
        #expect(Set(rebuilt.map(\.id)) == [first.id, second.id])
        #expect(rebuilt.first { $0.id == first.id }?.takenAt == utc(8, 1))
        #expect(rebuilt.first { $0.id == second.id }?.takenAt == utc(9, 1))
        #expect(try await store.image(of: first.id) == Sample.photoImage(seed: 1))
        #expect(try await store.image(of: second.id) == Sample.photoImage(seed: 2))
        #expect(try Set(indexEntries(in: directory).map(\.id)) == [first.id, second.id])
        // The copy of the damaged index is kept as is, and the sweep does not touch it.
        let copies = damagedCopies(in: directory)
        #expect(copies.count == 1)
        let backup = directory.appendingPathComponent(try #require(copies.first))
        #expect(try String(contentsOf: backup, encoding: .utf8) == "x")

        try await store.delete(photoID: first.id)
        let added = bodyPhoto(.side)
        try await store.save(added, image: Sample.photoImage(seed: 3))
        #expect(Set(try await store.photos().map(\.id)) == [second.id, added.id])
        #expect(damagedCopies(in: directory) == copies)
    }

    /// A second corruption keeps its own copy, without overwriting the first.
    @Test func eachCorruptionKeepsItsOwnCopy() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory, calendar: Fixed.calendar, now: { Fixed.t0 })
        try await store.save(bodyPhoto(.front), image: Sample.photoImage(seed: 1))
        try damageIndex(in: directory)
        _ = try await store.photos()
        try "y".write(to: directory.appendingPathComponent("index.json"), atomically: true, encoding: .utf8)
        _ = try await store.photos()
        let contents = try damagedCopies(in: directory).map {
            try String(contentsOf: directory.appendingPathComponent($0), encoding: .utf8)
        }
        #expect(contents.sorted() == ["x", "y"])
    }

    /// A copy that cannot be written aborts the rebuild: the damaged index stays as is, no image is touched.
    @Test func aFailedCopyLeavesTheDamagedIndexUntouched() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory, calendar: Fixed.calendar, now: { Fixed.t0 })
        let photo = bodyPhoto(.front)
        try await store.save(photo, image: Sample.photoImage(seed: 1))
        try damageIndex(in: directory)
        let before = files(in: directory)
        // A read-only folder: the copy cannot be written there.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
        await #expect(throws: (any Error).self) { _ = try await store.photos() }
        await #expect(throws: (any Error).self) { try await store.save(bodyPhoto(.side), image: Sample.photoImage(seed: 2)) }
        #expect(files(in: directory) == before)
        #expect(try String(contentsOf: directory.appendingPathComponent("index.json"), encoding: .utf8) == "x")
        // With the folder writable again, the rebuild goes through.
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        #expect(try await store.photos().map(\.id) == [photo.id])
        #expect(damagedCopies(in: directory).count == 1)
    }

    /// Twelve recovered images, three per day: none shares its pose and day with another, so all are visible.
    /// Then replacing the front photo of one of those days (only the confirmed photo goes) leaves the other eleven in place.
    @Test func twelveRecoveredImagesSurviveAReplaceOnTheirDay() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory, calendar: Fixed.calendar, now: { Fixed.t0 })
        var ids: [UUID] = []
        for day in 1...4 {
            for shot in 0..<3 {
                let photo = bodyPhoto(.front)
                try await store.save(photo, image: Sample.photoImage(seed: UInt8(ids.count + 1)))
                try setFileDate(utc(8, day, minutes: shot), of: photo.id, in: directory)
                ids.append(photo.id)
            }
        }
        try damageIndex(in: directory)

        let rebuilt = try await store.photos()
        #expect(Set(rebuilt.map(\.id)) == Set(ids))
        let slots = rebuilt.map { "\($0.pose)-\(Fixed.calendar.startOfDay(for: $0.takenAt))" }
        #expect(Set(slots).count == 12)
        // The usual order of a shoot: front, side, back.
        #expect(rebuilt.first { $0.id == ids[0] }?.pose == .front)
        #expect(rebuilt.first { $0.id == ids[1] }?.pose == .side)
        #expect(rebuilt.first { $0.id == ids[2] }?.pose == .back)

        // What `BodyPhotoService.save(…, replacing:)` does: the new photo, then the deletion of the only confirmed photo.
        let shown = try #require(rebuilt.first { $0.pose == .front && Fixed.calendar.isDate($0.takenAt, inSameDayAs: utc(8, 1)) })
        let new = bodyPhoto(.front, takenAt: utc(8, 1, minutes: 30))
        try await store.save(new, image: Sample.photoImage(seed: 50))
        try await store.delete(photoID: shown.id)
        let remaining = Set(try await store.photos().map(\.id))
        #expect(remaining == Set(ids.filter { $0 != shown.id } + [new.id]))
    }

    /// With no readable file date, each image gets a day of its own, going back from the day before the rebuild.
    @Test func undatedImagesGetOneDayEach() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory, calendar: Fixed.calendar, now: { Fixed.t0 }, fileDate: { _ in nil })
        var ids: [UUID] = []
        for seed in 1...5 {
            let photo = bodyPhoto(.front)
            try await store.save(photo, image: Sample.photoImage(seed: UInt8(seed)))
            ids.append(photo.id)
        }
        try damageIndex(in: directory)

        let rebuilt = try await store.photos()
        #expect(Set(rebuilt.map(\.id)) == Set(ids))
        let days = Set(rebuilt.map { Fixed.calendar.startOfDay(for: $0.takenAt) })
        #expect(days.count == 5)
        let today = Fixed.calendar.startOfDay(for: Fixed.t0)
        let yesterday = try #require(Fixed.calendar.date(byAdding: .day, value: -1, to: today))
        #expect(days.allSatisfy { $0 < today })
        #expect(days.contains(yesterday))
    }

    /// The entries that are still readable in a damaged index come back as they are; only the image with no readable entry is guessed.
    @Test func damagedIndexKeepsItsReadableEntries() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory, calendar: Fixed.calendar, now: { Fixed.t0 })
        let intact = bodyPhoto(.side, takenAt: noonUTC(2026, 8, 1))
        let lost = bodyPhoto(.back, takenAt: noonUTC(2026, 9, 1))
        try await store.save(intact, image: Sample.photoImage(seed: 1))
        try await store.save(lost, image: Sample.photoImage(seed: 2))
        try setFileDate(utc(9, 1), of: lost.id, in: directory)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let intactJSON = try #require(String(data: try encoder.encode(intact), encoding: .utf8))
        let damaged = "[\(intactJSON), {\"id\": \"\(lost.id.uuidString)\", \"pose\": \"upside-down\"}]"
        try damaged.write(to: directory.appendingPathComponent("index.json"), atomically: true, encoding: .utf8)
        // A missing thumbnail is replaced by a copy of the image: the photo can still be displayed.
        try FileManager.default.removeItem(at: directory.appendingPathComponent("\(lost.id.uuidString)-thumb.jpg"))

        let rebuilt = try await store.photos()
        #expect(rebuilt.count == 2)
        #expect(rebuilt.contains(intact))
        let guessed = try #require(rebuilt.first { $0.id == lost.id })
        #expect(guessed.takenAt == utc(9, 1))
        #expect(try await store.image(of: lost.id)?.thumbnail == Sample.photoImage(seed: 2).image)
    }

    @Test func emptyIndexFileIsRebuilt() async throws {
        let directory = temporaryDirectory()
        let store = FileBodyPhotoStore(directory: directory, calendar: Fixed.calendar, now: { Fixed.t0 })
        let photo = bodyPhoto(.front)
        try await store.save(photo, image: Sample.photoImage(seed: 1))
        try Data().write(to: directory.appendingPathComponent("index.json"))
        #expect(try await store.photos().map(\.id) == [photo.id])
    }
}

/// The dating and pose rules for recovered images.
@Suite struct BodyPhotoIndexRepairTests {
    private let calendar = Fixed.calendar

    /// A day that already has its three poses: as a last resort, the fourth image takes front, side, back in turn.
    @Test func aFourthImageOnAFullDayFallsBackToAlternatingPoses() {
        let images = (0..<4).map { BodyPhotoIndexRepair.Image(id: UUID(), fileDate: utc(8, 1, minutes: $0)) }
        let entries = BodyPhotoIndexRepair.entries(for: images, existing: [], now: Fixed.t0, calendar: calendar)
        #expect(entries.map(\.pose) == [.front, .side, .back, .front])
    }

    /// A pose already taken that day by a re-read entry is not given again.
    @Test func posesTakenByReadableEntriesAreSkipped() {
        let kept = BodyPhoto(id: UUID(), pose: .front, takenAt: utc(8, 1), createdAt: utc(8, 1))
        let image = BodyPhotoIndexRepair.Image(id: UUID(), fileDate: utc(8, 1, minutes: 5))
        let entries = BodyPhotoIndexRepair.entries(for: [image], existing: [kept], now: Fixed.t0, calendar: calendar)
        #expect(entries.map(\.pose) == [.side])
    }

    /// An image with no date skips the days that already have a photo.
    @Test func undatedImagesSkipDaysThatHavePhotos() throws {
        let today = calendar.startOfDay(for: Fixed.t0)
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let kept = BodyPhoto(id: UUID(), pose: .back, takenAt: yesterday.addingTimeInterval(3_600), createdAt: yesterday)
        let image = BodyPhotoIndexRepair.Image(id: UUID(), fileDate: nil)
        let entries = BodyPhotoIndexRepair.entries(for: [image], existing: [kept], now: Fixed.t0, calendar: calendar)
        let twoDaysAgo = try #require(calendar.date(byAdding: .day, value: -2, to: today))
        #expect(entries.count == 1 && calendar.isDate(entries[0].takenAt, inSameDayAs: twoDaysAgo))
    }
}
