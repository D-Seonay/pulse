import Foundation
import SwiftUI

/// Un cache borné : au-delà de `limit` valeurs, la moins récemment lue part. Une valeur lue redevient la plus récente.
struct BoundedCache<Key: Hashable, Value> {
    let limit: Int
    private var values: [Key: Value] = [:]
    /// Les clés, de la moins récemment lue à la plus récente.
    private var order: [Key] = []

    init(limit: Int) {
        self.limit = max(1, limit)
    }

    var count: Int { values.count }
    var isEmpty: Bool { values.isEmpty }

    /// La valeur de `key`, qui devient la plus récente ; `nil` si elle n'y est pas.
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

    /// Ne garde que les clés de `keys`.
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

/// Les vignettes décodées d'un modèle de photos : une vignette n'est décodée qu'une fois, pas à chaque passage de sa case dans
/// `body` (#208). Borné, pour qu'une longue frise ne garde pas toutes ses images décodées. Il appartient au modèle, qui n'y
/// laisse que les vignettes qu'il détient : quand la section des photos de corps se reverrouille et oublie ses vignettes, les
/// images décodées partent avec elles.
@MainActor
final class DecodedPhotoCache {
    /// De quoi couvrir plusieurs écrans de vignettes (400 px de grand côté, moins d'un Mo décodée).
    static let defaultLimit = 36

    private var images: BoundedCache<UUID, Image>

    init(limit: Int = DecodedPhotoCache.defaultLimit) {
        images = BoundedCache(limit: limit)
    }

    var count: Int { images.count }
    var isEmpty: Bool { images.isEmpty }

    /// L'image de la photo `id`, décodée depuis `data` la première fois ; `nil` si les octets ne sont pas une image.
    func image(for id: UUID, data: Data) -> Image? {
        if let cached = images.value(for: id) { return cached }
        guard let decoded = Image(photoData: data) else { return nil }
        images.insert(decoded, for: id)
        return decoded
    }

    /// Ne garde que les photos de `ids` : celles dont le modèle détient encore la vignette.
    func keep(_ ids: Set<UUID>) {
        images.keep(ids)
    }
}
