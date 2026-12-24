import Foundation
import PulseDomain
import PulseServices

/// In-memory body photos whose export waits for a green light: the test can relock while the archive is written.
/// The archive has a unique name, which no other test recreates.
actor GatedExportBodyPhotoStore: BodyPhotoStore {
    private let inner = InMemoryBodyPhotoStore()
    private var release: CheckedContinuation<Void, Never>?
    /// True as soon as the export waits for its green light.
    private(set) var isExporting = false
    /// The archive written, once the green light is given.
    private(set) var archive: URL?

    func photos() async throws -> [BodyPhoto] {
        try await inner.photos()
    }

    func image(of photoID: UUID) async throws -> PhotoImage? {
        try await inner.image(of: photoID)
    }

    func save(_ photo: BodyPhoto, image: PhotoImage) async throws {
        try await inner.save(photo, image: image)
    }

    func delete(photoID: UUID) async throws {
        try await inner.delete(photoID: photoID)
    }

    func deleteAll() async throws {
        try await inner.deleteAll()
    }

    func exportArchive(to directory: URL) async throws -> URL {
        isExporting = true
        await withCheckedContinuation { release = $0 }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("gated-\(UUID().uuidString).zip")
        try Data([1]).write(to: url)
        archive = url
        return url
    }

    /// Lets the export write its archive.
    func open() {
        release?.resume()
        release = nil
    }
}
