import Foundation
import PulseDomain
import PulseServices

/// In-memory session photos whose add waits for a green light: the test can discard the session during the write.
actor GatedSessionPhotoRepository: SessionPhotoRepository {
    private let inner = InMemorySessionPhotoRepository()
    private var release: CheckedContinuation<Void, Never>?
    /// True as soon as an add waits for its green light.
    private(set) var isAdding = false

    func photos(for sessionID: UUID) async throws -> [SessionPhoto] {
        try await inner.photos(for: sessionID)
    }

    func image(of photoID: UUID) async throws -> PhotoImage? {
        try await inner.image(of: photoID)
    }

    func add(_ photo: SessionPhoto, image: PhotoImage) async throws {
        isAdding = true
        await withCheckedContinuation { release = $0 }
        try await inner.add(photo, image: image)
    }

    func delete(photoID: UUID) async throws {
        try await inner.delete(photoID: photoID)
    }

    func deleteAll(sessionID: UUID) async throws {
        try await inner.deleteAll(sessionID: sessionID)
    }

    /// Lets the waiting add write its photo.
    func open() {
        release?.resume()
        release = nil
    }
}

/// A loader suspended until the test opens it.
actor LoaderGate {
    private var isOpen = false
    private var waiter: CheckedContinuation<Void, Never>?
    /// True as soon as the loader waits.
    private(set) var isWaiting = false

    func wait() async {
        guard !isOpen else { return }
        isWaiting = true
        await withCheckedContinuation { waiter = $0 }
    }

    func open() {
        isOpen = true
        waiter?.resume()
        waiter = nil
    }
}
