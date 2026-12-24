import Foundation
@testable import PhotosFeature
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing

/// A session discarded without being saved during a photo add: nothing must remain in iCloud.
@MainActor
struct SessionPhotosDiscardTests {
    private let sessionID = UUID()

    private func service(_ repository: any SessionPhotoRepository) -> SessionPhotoService {
        SessionPhotoService(repository: repository, timeZone: .gmt, now: { PhotosTestClock.date("2026-08-01T18:42") })
    }

    /// An image still loading when the session is discarded: neither it nor the photo already added remain.
    @Test func discardDuringALoadKeepsNothing() async throws {
        let repository = InMemorySessionPhotoRepository()
        let model = SessionPhotosModel(service: service(repository), sessionID: sessionID, calendar: PhotosTestClock.calendar)
        let gate = LoaderGate()
        let first: @Sendable () async -> Data? = { TestImages.jpeg() }
        let gated: @Sendable () async -> Data? = {
            await gate.wait()
            return TestImages.jpeg()
        }
        let third: @Sendable () async -> Data? = { TestImages.jpeg() }
        let adding = Task { await model.add(loading: [first, gated, third]) }
        while await !gate.isWaiting { await Task.yield() }
        #expect(model.photos.count == 1)

        await model.discard()
        await gate.open()
        await adding.value
        #expect(model.photos.isEmpty)
        #expect(try await repository.photos(for: sessionID).isEmpty)
        #expect(model.announcement == nil && model.errorMessage == nil)
        #expect(!model.isAdding && !model.canAdd)
    }

    /// A photo whose write finishes after the discard is deleted as soon as it is written.
    @Test func photoWrittenDuringTheDiscardIsDeleted() async throws {
        let repository = GatedSessionPhotoRepository()
        let model = SessionPhotosModel(service: service(repository), sessionID: sessionID, calendar: PhotosTestClock.calendar)
        let adding = Task { await model.add([TestImages.jpeg()]) }
        while await !repository.isAdding { await Task.yield() }

        // The discard waits in the service queue for the add in progress to finish.
        let discarding = Task { await model.discard() }
        while !model.isDiscarded { await Task.yield() }
        await repository.open()
        await discarding.value
        await adding.value
        #expect(try await repository.photos(for: sessionID).isEmpty)
        #expect(model.photos.isEmpty)
        // Idempotent: a second call changes nothing.
        await model.discard()
        #expect(try await repository.photos(for: sessionID).isEmpty)
    }

    /// `discard` only touches the model's session.
    @Test func discardLeavesOtherSessionsAlone() async throws {
        let repository = InMemorySessionPhotoRepository()
        let photos = service(repository)
        let other = UUID()
        _ = try await photos.add(TestImages.jpeg(), to: other)
        _ = try await photos.add(TestImages.jpeg(), to: sessionID)
        let model = SessionPhotosModel(service: photos, sessionID: sessionID, calendar: PhotosTestClock.calendar)
        await model.load()
        await model.discard()
        #expect(try await repository.photos(for: sessionID).isEmpty)
        #expect(try await repository.photos(for: other).count == 1)
    }
}
