import Foundation
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing

struct BodyPhotoServiceTests {
    private let store = InMemoryBodyPhotoStore()
    private let measurements = InMemoryBodyMeasurementRepository()
    /// Specific to the test: tests run in parallel and `discardExport` deletes the whole folder.
    private let exportDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PulseBodyPhotoExport-\(UUID().uuidString)", isDirectory: true)

    private func makeService() -> BodyPhotoService {
        BodyPhotoService(store: store, measurements: measurements, calendar: TestClock.calendar, timeZone: .gmt,
                         exportDirectory: exportDirectory, now: { TestClock.date("2026-11-20T12:00") })
    }

    private func processed() throws -> ProcessedPhoto {
        try PhotoProcessor.process(TestImages.jpeg(), timeZone: .gmt)
    }

    private func weighing(_ date: String, _ kg: Double) -> BodyMeasurement {
        let day = TestClock.date(date)
        return BodyMeasurement(date: day, weightKg: kg, source: .manual, createdAt: day, updatedAt: day)
    }

    @Test func saveReplacesTheConfirmedPhoto() async throws {
        let service = makeService()
        let first = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T08:00"))
        let second = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T20:00"),
                                            replacing: first.id)
        let stored = try await service.photos()
        #expect(stored.map(\.id) == [second.id])
        #expect(try await service.image(of: first.id) == nil)
        #expect(try await service.thumbnail(of: second.id) != nil)
    }

    /// The photo list reads only the thumbnails: no full image is opened (#208).
    @Test func thumbnailsDoNotReadTheFullImages() async throws {
        let service = makeService()
        let processed = try processed()
        let photo = try await service.save(processed, pose: .front, takenAt: TestClock.date("2026-11-01T08:00"))
        let before = await store.imageReads
        #expect(try await service.thumbnail(of: photo.id) == processed.image.thumbnail)
        #expect(await store.imageReads == before)
        #expect(try await service.thumbnail(of: UUID()) == nil)
    }

    /// Only the confirmed photo leaves: the other photos of the same slot (hidden by the timeline, which shows only one) stay.
    @Test func saveDeletesOnlyTheConfirmedPhotoOfTheSlot() async throws {
        let service = makeService()
        let day = TestClock.date("2026-11-01T08:00")
        var slot: [BodyPhoto] = []
        for hour in 8...11 {
            slot.append(try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T\(hour):00")))
        }
        let shown = try #require(try await service.existing(pose: .front, on: day))
        #expect(shown.id == slot[3].id)
        let new = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T12:00"), replacing: shown.id)
        #expect(Set(try await service.photos().map(\.id)) == Set(slot.prefix(3).map(\.id) + [new.id]))
    }

    /// Without a confirmed replacement, nothing is deleted.
    @Test func saveWithoutConfirmationDeletesNothing() async throws {
        let service = makeService()
        let old = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T08:00"))
        let new = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T20:00"))
        #expect(Set(try await service.photos().map(\.id)) == [old.id, new.id])
    }

    @Test func saveKeepsOtherPosesAndDays() async throws {
        let service = makeService()
        let front = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T08:00"))
        let side = try await service.save(processed(), pose: .side, takenAt: TestClock.date("2026-11-01T08:00"))
        let nextDay = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-02T08:00"))
        #expect(Set(try await service.photos().map(\.id)) == [front.id, side.id, nextDay.id])
        let days = try await service.days()
        #expect(days.count == 2)
        #expect(days[0].photos[.front]?.id == nextDay.id)
        #expect(days[1].photos[.front]?.id == front.id && days[1].photos[.side]?.id == side.id)
    }

    @Test func savedPhotoCarriesTheChosenDateAndTheClock() async throws {
        let service = makeService()
        let taken = TestClock.date("2026-10-28T09:00")
        let saved = try await service.save(processed(), pose: .back, takenAt: taken)
        #expect(saved.pose == .back && saved.takenAt == taken && saved.createdAt == TestClock.date("2026-11-20T12:00"))
    }

    /// Concurrent saves replacing the same confirmed photo: only it leaves, each new one stays.
    @Test func concurrentSavesReplacingOnePhotoDeleteOnlyIt() async throws {
        let service = makeService()
        let photo = try processed()
        let day = TestClock.date("2026-11-01T08:00")
        let confirmed = try await service.save(photo, pose: .front, takenAt: day)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<5 { group.addTask { _ = try await service.save(photo, pose: .front, takenAt: day, replacing: confirmed.id) } }
            try await group.waitForAll()
        }
        let stored = try await service.photos()
        #expect(stored.count == 5 && !stored.contains { $0.id == confirmed.id })
    }

    /// Body photos have no other copy: a replacement whose write fails keeps the old photo.
    @Test func aFailedReplaceKeepsTheOldPhoto() async throws {
        let failing = FailingBodyPhotoStore()
        let service = BodyPhotoService(store: failing, measurements: measurements, calendar: TestClock.calendar, timeZone: .gmt,
                                       now: { TestClock.date("2026-11-20T12:00") })
        let old = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T08:00"))
        await failing.setFailsSave(true)
        await #expect(throws: FailingBodyPhotoStore.Failure.self) {
            _ = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T20:00"), replacing: old.id)
        }
        #expect(try await service.photos().map(\.id) == [old.id])
        #expect(try await service.image(of: old.id) != nil)
    }

    /// The new photo is written: a failure to delete the old one does not make the add fail. The old one stays, extra
    /// but never deleted without confirmation; the next replacement removes only the confirmed photo.
    @Test func aFailedDeleteOfTheOldPhotoStillSavesTheNewOne() async throws {
        let failing = FailingBodyPhotoStore()
        let service = BodyPhotoService(store: failing, measurements: measurements, calendar: TestClock.calendar, timeZone: .gmt,
                                       now: { TestClock.date("2026-11-20T12:00") })
        let old = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T08:00"))
        await failing.setFailsDelete(true)
        let new = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T20:00"), replacing: old.id)
        #expect(Set(try await service.photos().map(\.id)) == [old.id, new.id])
        await failing.setFailsDelete(false)
        let third = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T21:00"), replacing: new.id)
        #expect(Set(try await service.photos().map(\.id)) == [old.id, third.id])
    }

    @Test func existingFindsSamePoseSameDay() async throws {
        let service = makeService()
        let saved = try await service.save(processed(), pose: .side, takenAt: TestClock.date("2026-11-01T08:00"))
        #expect(try await service.existing(pose: .side, on: TestClock.date("2026-11-01T22:00"))?.id == saved.id)
        #expect(try await service.existing(pose: .front, on: TestClock.date("2026-11-01T08:00")) == nil)
        #expect(try await service.existing(pose: .side, on: TestClock.date("2026-11-02T08:00")) == nil)
    }

    @Test func processReadsAnImage() async throws {
        let service = makeService()
        let result = try await service.process(TestImages.jpeg())
        #expect(!result.image.image.isEmpty && !result.image.thumbnail.isEmpty)
        await #expect(throws: PhotoProcessingError.unreadable) { try await service.process(Data([1, 2, 3])) }
    }

    @Test func weightChangeReadsMeasurements() async throws {
        for weighing in [weighing("2026-08-01T07:00", 70), weighing("2026-10-28T07:00", 68.6)] {
            try await measurements.save(weighing)
        }
        let change = try await makeService().weightChange(from: TestClock.date("2026-08-04T10:00"),
                                                          to: TestClock.date("2026-10-30T10:00"))
        #expect(try abs(#require(change) - -1.4) < 0.01)
    }

    @Test func weightChangeIsNilWithoutATrendOnBothDates() async throws {
        try await measurements.save(weighing("2026-08-01T07:00", 70))
        let change = try await makeService().weightChange(from: TestClock.date("2026-08-04T10:00"),
                                                          to: TestClock.date("2026-10-30T10:00"))
        #expect(change == nil)
    }

    @Test func weightChangeReadsEnoughWeighingsForTheTrendBeforeTheFirstDate() async throws {
        // The trend of August 14 (most recent point in the 7 days before the 20th) averages the 8th (71) and the 14th (70): 70.5.
        for weighing in [weighing("2026-08-08T07:00", 71), weighing("2026-08-14T07:00", 70), weighing("2026-10-28T07:00", 68.5)] {
            try await measurements.save(weighing)
        }
        let change = try await makeService().weightChange(from: TestClock.date("2026-08-20T10:00"),
                                                          to: TestClock.date("2026-10-30T10:00"))
        #expect(try abs(#require(change) - -2.0) < 0.01)
    }

    @Test func weightChangeCountsAWeighingOfTheLastDay() async throws {
        try await measurements.save(weighing("2026-08-01T07:00", 70))
        try await measurements.save(weighing("2026-10-30T23:30", 68.5))
        let change = try await makeService().weightChange(from: TestClock.date("2026-08-04T10:00"),
                                                          to: TestClock.date("2026-10-30T10:00"))
        #expect(try abs(#require(change) - -1.5) < 0.01)
    }

    @Test func weightSpanGivesTheTrendOnBothDates() async throws {
        for weighing in [weighing("2026-08-01T07:00", 70), weighing("2026-10-28T07:00", 68.6)] {
            try await measurements.save(weighing)
        }
        let span = try #require(try await makeService().weightSpan(from: TestClock.date("2026-08-04T10:00"),
                                                                   to: TestClock.date("2026-10-30T10:00")))
        #expect(abs(span.before - 70) < 0.01)
        #expect(abs(span.after - 68.6) < 0.01)
        #expect(abs(span.change - -1.4) < 0.01)
    }

    @Test func deleteRemovesOnePhoto() async throws {
        let service = makeService()
        let kept = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T08:00"))
        let removed = try await service.save(processed(), pose: .back, takenAt: TestClock.date("2026-11-01T08:00"))
        try await service.delete(photoID: removed.id)
        #expect(try await service.photos().map(\.id) == [kept.id])
    }

    @Test func deleteAllEmptiesTheStore() async throws {
        let service = makeService()
        _ = try await service.save(processed(), pose: .front, takenAt: TestClock.date("2026-11-01T08:00"))
        _ = try await service.save(processed(), pose: .back, takenAt: TestClock.date("2026-11-02T08:00"))
        try await service.deleteAll()
        #expect(try await service.photos().isEmpty)
        #expect(try await service.days().isEmpty)
    }

    @Test func exportWritesIntoTheExportFolderAndDiscardRemovesIt() async throws {
        let service = makeService()
        let url = try await service.exportArchive()
        #expect(url.deletingLastPathComponent().standardizedFileURL == exportDirectory.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: url.path))
        await service.discardExport()
        #expect(!FileManager.default.fileExists(atPath: exportDirectory.path))
        await service.discardExport()
    }

    @Test func lockIsEnabledByDefault() {
        let suite = "pulse.tests.bodyPhotoLock.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let lock = UserDefaultsBodyPhotoLockStore(suiteName: suite)
        #expect(lock.isLockEnabled)
        lock.setLockEnabled(false)
        #expect(!lock.isLockEnabled)
        #expect(!UserDefaultsBodyPhotoLockStore(suiteName: suite).isLockEnabled)
        lock.setLockEnabled(true)
        #expect(lock.isLockEnabled)
    }

    @Test func inMemoryLockStartsEnabledAndFollowsTheSetting() {
        let lock = InMemoryBodyPhotoLockStore()
        #expect(lock.isLockEnabled)
        lock.setLockEnabled(false)
        #expect(!lock.isLockEnabled)
        #expect(!InMemoryBodyPhotoLockStore(isLockEnabled: false).isLockEnabled)
    }
}

/// In-memory body photos whose write or delete fails on demand (disk full, file protection).
private actor FailingBodyPhotoStore: BodyPhotoStore {
    struct Failure: Error {}

    private let inner = InMemoryBodyPhotoStore()
    private var failsSave = false
    private var failsDelete = false

    func setFailsSave(_ fails: Bool) { failsSave = fails }
    func setFailsDelete(_ fails: Bool) { failsDelete = fails }

    func photos() async throws -> [BodyPhoto] { try await inner.photos() }
    func image(of photoID: UUID) async throws -> PhotoImage? { try await inner.image(of: photoID) }

    func save(_ photo: BodyPhoto, image: PhotoImage) async throws {
        if failsSave { throw Failure() }
        try await inner.save(photo, image: image)
    }

    func delete(photoID: UUID) async throws {
        if failsDelete { throw Failure() }
        try await inner.delete(photoID: photoID)
    }

    func deleteAll() async throws { try await inner.deleteAll() }
    func exportArchive(to directory: URL) async throws -> URL { try await inner.exportArchive(to: directory) }
}
