import Foundation
import SwiftUI

/// A bounded cache: beyond `limit` values, the least recently read one goes. A value read becomes the most recent again.
struct BoundedCache<Key: Hashable, Value> {
    let limit: Int
    private var values: [Key: Value] = [:]
    /// The keys, from least recently read to most recent.
    private var order: [Key] = []

    init(limit: Int) {
        self.limit = max(1, limit)
    }

    var count: Int { values.count }
    var isEmpty: Bool { values.isEmpty }

    /// The value of `key`, which becomes the most recent; `nil` if it is not there.
    mutating func value(for key: Key) -> Value? {
        guard let value = values[key] else { return nil }
        touch(key)
        return value
    }

    mutating func insert(_ value: Value, for key: Key) {
        values[key] = value
        touch(key)
        while order.count > limit {
            values[order.removeFirst()] = nil
        }
    }

    /// Keeps only the keys of `keys`.
    mutating func keep(_ keys: Set<Key>) {
        guard values.keys.contains(where: { !keys.contains($0) }) else { return }
        values = values.filter { keys.contains($0.key) }
        order.removeAll { !keys.contains($0) }
    }

    private mutating func touch(_ key: Key) {
        if let index = order.firstIndex(of: key) { order.remove(at: index) }
        order.append(key)
    }
}

/// The decoded thumbnails of a photos model: a thumbnail is decoded only once, not on each pass of its box through
/// `body` (#208). Bounded, so a long strip does not keep all its images decoded. It belongs to the model, which leaves in
/// it only the thumbnails it holds: when the body photos section relocks and forgets its thumbnails, the decoded images
/// go with them.
@MainActor
final class DecodedPhotoCache {
    /// Enough to cover several screens of thumbnails (400 px on the long side, under 1 MB decoded).
    static let defaultLimit = 36

    private var images: BoundedCache<UUID, Image>

    init(limit: Int = DecodedPhotoCache.defaultLimit) {
        images = BoundedCache(limit: limit)
    }

    var count: Int { images.count }
    var isEmpty: Bool { images.isEmpty }

    /// The image of photo `id`, decoded from `data` the first time; `nil` if the bytes are not an image.
    func image(for id: UUID, data: Data) -> Image? {
        if let cached = images.value(for: id) { return cached }
        guard let decoded = Image(photoData: data) else { return nil }
        images.insert(decoded, for: id)
        return decoded
    }

    /// Keeps only the photos of `ids`: those whose thumbnail the model still holds.
    func keep(_ ids: Set<UUID>) {
        images.keep(ids)
    }
}
