import Foundation
@testable import PulseDomain
import Testing

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Test func aPainEpisodeIsActiveUntilHealed() {
    var episode = PainEpisode(area: .shoulders, intensity: .pain, startedAt: t0, createdAt: t0, updatedAt: t0)
    #expect(episode.isActive)
    episode.healedAt = t0.addingTimeInterval(86_400)
    #expect(!episode.isActive)
}

@Test func exportDocumentCarriesPainEpisodes() throws {
    var doc = ExportDocument.empty(exportedAt: t0, appVersion: "1.0 (1)", schemaVersion: 17, contentVersion: "1.0.0", locale: "fr_FR")
    #expect(doc.painEpisodes.isEmpty)
    doc.painEpisodes = [PainEpisode(area: .knees, intensity: .unusable, startedAt: t0, lastAskedAt: t0, healedAt: nil,
                                    createdAt: t0, updatedAt: t0)]
    let back = try ExportCoding.decoder().decode(ExportDocument.self, from: ExportCoding.encoder().encode(doc))
    #expect(back == doc)
}
