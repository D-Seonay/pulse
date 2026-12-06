import Foundation
@testable import PhotosFeature
import PulseDomain
import PulseServices
import PulseTestSupport
import SwiftUI
import Testing

struct BoundedCacheTests {
    @Test func theLeastRecentlyReadValueLeavesFirst() {
        var cache = BoundedCache<String, Int>(limit: 2)
        cache.insert(1, for: "a")
        cache.insert(2, for: "b")
        #expect(cache.value(for: "a") == 1, "« a », relue, redevient la plus récente")
        cache.insert(3, for: "c")
        #expect(cache.count == 2)
        #expect(cache.value(for: "b") == nil)
        #expect(cache.value(for: "a") == 1 && cache.value(for: "c") == 3)
    }

    @Test func keepDropsEveryOtherKey() {
        var cache = BoundedCache<String, Int>(limit: 4)
        cache.insert(1, for: "a")
        cache.insert(2, for: "b")
        cache.insert(3, for: "c")
        cache.keep(["b"])
        #expect(cache.count == 1 && cache.value(for: "b") == 2)
        cache.keep([])
        #expect(cache.isEmpty)
        cache.insert(4, for: "d")
        cache.insert(5, for: "e")
        #expect(cache.count == 2, "Les clés retirées ne comptent plus dans la limite")
    }
}

/// Les vignettes décodées suivent celles que le modèle détient : rien ne reste après un reverrouillage (#208).
@MainActor
struct DecodedPhotoCacheTests: BodyPhotosModelTesting {
    let service = Self.makeService()

    @Test func aThumbnailIsDecodedOnceAndTheCacheIsBounded() {
        let cache = DecodedPhotoCache(limit: 2)
        let data = TestImages.jpeg()
        let ids = [UUID(), UUID(), UUID()]
        #expect(cache.image(for: ids[0], data: data) != nil)
        #expect(cache.image(for: ids[0], data: Data()) != nil, "La seconde lecture vient du cache, sans décoder")
        #expect(cache.image(for: ids[1], data: data) != nil && cache.image(for: ids[2], data: data) != nil)
        #expect(cache.count == 2)
        #expect(cache.image(for: UUID(), data: Data([1, 2, 3])) == nil, "Des octets qui ne sont pas une image ne sont pas gardés")
        #expect(cache.count == 2)
    }

    @Test func relockingForgetsTheDecodedThumbnails() async throws {
        let photo = try await seed(.front, "2026-11-01T08:00")
        let kept = try await seed(.side, "2026-11-01T08:00")
        let model = await unlockedModel(StubOwnerAuthentication())
        for id in [photo.id, kept.id] {
            let data = try #require(model.thumbnails[id])
            #expect(model.decoded.image(for: id, data: data) != nil)
        }
        #expect(model.decoded.count == 2)

        #expect(await model.delete(photo.id))
        #expect(model.decoded.count == 1, "Une photo supprimée emporte son image décodée")

        model.scenePhaseChanged(.background)
        #expect(model.lockState == .locked && model.thumbnails.isEmpty)
        #expect(model.decoded.isEmpty)
    }
}
