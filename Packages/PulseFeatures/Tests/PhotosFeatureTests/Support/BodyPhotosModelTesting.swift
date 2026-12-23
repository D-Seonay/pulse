import Foundation
@testable import PhotosFeature
import PulseDomain
import PulseServices
import PulseTestSupport
import Testing

/// What the body photo model tests share: a service on an in-memory repository and a fixed clock (Friday, November 20,
/// 2026, noon, in Paris), seeded photos and a model already unlocked.
@MainActor
protocol BodyPhotosModelTesting {
    var service: BodyPhotoService { get }
}

enum BodyPhotosTestText {
    static let unlockReason = "Déverrouille tes photos de corps."
    static let notice = "Sur cet iPhone seulement. Ni iCloud, ni sauvegarde. Exporte-les avant de changer de téléphone."
    static let noPasscode = "Sans code sur cet iPhone, ces photos ne sont ni chiffrées ni verrouillables."
}

extension BodyPhotosModelTesting {
    static func makeService() -> BodyPhotoService {
        BodyPhotoService(store: InMemoryBodyPhotoStore(), measurements: InMemoryBodyMeasurementRepository(),
                         calendar: PhotosTestClock.calendar, timeZone: PhotosTestClock.calendar.timeZone,
                         exportDirectory: uniqueExportDirectory(), now: { PhotosTestClock.date("2026-11-20T12:00") })
    }

    /// An export folder specific to the test: tests run in parallel, and the end of an export (which deletes its folder)
    /// must never take away the archive that another is writing.
    static func uniqueExportDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("PulseBodyPhotoExport-\(UUID().uuidString)", isDirectory: true)
    }

    func makeModel(_ authentication: StubOwnerAuthentication?,
                   lock: any BodyPhotoLockStore = InMemoryBodyPhotoLockStore()) -> BodyPhotosModel {
        BodyPhotosModel(service: service, authentication: authentication, lock: lock, calendar: PhotosTestClock.calendar,
                        now: { PhotosTestClock.date("2026-11-20T12:00") })
    }

    @discardableResult
    func seed(_ pose: BodyPose, _ date: String) async throws -> BodyPhoto {
        try await service.save(service.process(TestImages.jpeg()), pose: pose, takenAt: PhotosTestClock.date(date))
    }

    /// A model unlocked by a successful authentication.
    func unlockedModel(_ authentication: StubOwnerAuthentication) async -> BodyPhotosModel {
        let model = makeModel(authentication)
        await model.appear()
        return model
    }
}
