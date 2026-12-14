import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Une suppression marque la ligne au lieu de l'effacer : le miroir CloudKit propage la suppression aux autres appareils.
@Test func deletingAPainEpisodeMarksItsRow() async throws {
    let container = try TestContainer.make()
    let repository = SwiftDataPainEpisodeRepository(modelContainer: container)
    let episode = PainEpisode(area: .wrists, intensity: .discomfort, startedAt: Fixed.t0, createdAt: Fixed.t0, updatedAt: Fixed.t0)
    try await repository.save(episode)
    try await repository.delete(id: episode.id)
    let rows = try ModelContext(container).fetch(FetchDescriptor<StoredPainEpisode>())
    #expect(rows.count == 1 && rows.first?.deletedAt != nil)
    #expect(try await repository.episodes().isEmpty)
}

/// Une zone écrite par une version plus récente n'est pas rattachée à une autre : l'épisode est ignoré. Une intensité inconnue se
/// lit « douleur ».
@Test func unknownPainValuesAreReadSafely() async throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let unknownArea = StoredPainEpisode(PainEpisode(area: .knees, intensity: .pain, startedAt: Fixed.t0, createdAt: Fixed.t0,
                                                    updatedAt: Fixed.t0))
    unknownArea.area = "elbows"
    let unknownIntensity = StoredPainEpisode(PainEpisode(area: .knees, intensity: .pain, startedAt: Fixed.t1, createdAt: Fixed.t0,
                                                         updatedAt: Fixed.t0))
    unknownIntensity.intensity = "sharp"
    context.insert(unknownArea)
    context.insert(unknownIntensity)
    try context.save()
    let episodes = try await SwiftDataPainEpisodeRepository(modelContainer: container).episodes()
    #expect(episodes.map(\.id) == [unknownIntensity.id] && episodes.first?.intensity == .pain)
}
