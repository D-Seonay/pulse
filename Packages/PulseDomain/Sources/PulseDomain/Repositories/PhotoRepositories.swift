import Foundation

/// Session photos, synced by iCloud with the sessions.
public protocol SessionPhotoRepository: Sendable {
    /// The live photos of the session, sorted by `order` then `createdAt`.
    func photos(for sessionID: UUID) async throws -> [SessionPhoto]
    func image(of photoID: UUID) async throws -> PhotoImage?
    func add(_ photo: SessionPhoto, image: PhotoImage) async throws
    func delete(photoID: UUID) async throws
    func deleteAll(sessionID: UUID) async throws
}

/// Body photos, kept on the iPhone only, in protected files excluded from backups.
public protocol BodyPhotoStore: Sendable {
    /// The photos whose file exists, in no guaranteed order.
    func photos() async throws -> [BodyPhoto]
    func image(of photoID: UUID) async throws -> PhotoImage?
    /// The thumbnail alone (JPEG), without reading the whole image: a list of photos only needs it.
    func thumbnail(of photoID: UUID) async throws -> Data?
    /// Creates or replaces the photo with the same identifier.
    func save(_ photo: BodyPhoto, image: PhotoImage) async throws
    func delete(photoID: UUID) async throws
    func deleteAll() async throws
    /// Writes a zip archive of the images in `directory` and returns its URL.
    func exportArchive(to directory: URL) async throws -> URL
}

extension BodyPhotoStore {
    /// By default, the thumbnail of the fully read image: a file-based repository reads only the thumbnail file.
    public func thumbnail(of photoID: UUID) async throws -> Data? {
        try await image(of: photoID)?.thumbnail
    }
}

/// The iPhone passcode, which locks body photos.
public protocol DeviceOwnerAuthenticating: Sendable {
    /// True if the iPhone has a passcode: without one, no lock and no encryption.
    func isAvailable() async -> Bool
    func authenticate(reason: String) async -> Bool
}
