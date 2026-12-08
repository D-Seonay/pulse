import CheckInFeature
import Foundation
import PulseDomain
import Testing

/// La feuille d'une douleur (#245) : un signalement complet, le conseil de consulter, la correction d'un épisode.
@MainActor
struct PainEpisodeFormTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func aReportNeedsAZoneAndAnIntensity() {
        let form = PainEpisodeForm(now: t0)
        #expect(!form.canSave && !form.isEditing && form.corrected() == nil)
        form.area = .knees
        #expect(!form.canSave)
        form.intensity = .discomfort
        #expect(form.canSave && !form.advisesConsulting)
        form.intensity = .unusable
        #expect(form.advisesConsulting)
        form.isSaving = true
        #expect(!form.canSave)
    }

    @Test func aCorrectionKeepsTheEpisodeAndAppliesTheSheet() throws {
        let episode = PainEpisode(area: .shoulders, intensity: .unusable, startedAt: t0, lastAskedAt: t0, createdAt: t0, updatedAt: t0)
        let form = PainEpisodeForm(editing: episode, now: t0.addingTimeInterval(86_400))
        #expect(form.isEditing && form.canSave && form.advisesConsulting && !form.isHealed)
        form.area = .wrists
        form.isHealed = true
        #expect(!form.advisesConsulting)
        let corrected = try #require(form.corrected())
        #expect(corrected.id == episode.id && corrected.area == .wrists && corrected.lastAskedAt == t0)
        #expect(corrected.healedAt == t0.addingTimeInterval(86_400))
        form.isHealed = false
        #expect(form.corrected()?.healedAt == nil)
    }
}
