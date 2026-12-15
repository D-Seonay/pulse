import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// Une nuit enregistrée par l'iPhone, sans montre : l'accueil montre un score mesuré sur le sommeil, pas le check-in.
@MainActor
struct TodayModelSleepOnlyTests {
    @Test func aNightWithoutHeartDataStillGivesAScore() async throws {
        let fixture = TodayFixture(scenario: .sleepOnly)
        let model = fixture.makeModel()
        await model.refresh()
        guard case .scored(let recovery) = model.score else {
            Issue.record("Un score sur le sommeil seul était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(!recovery.isEstimated)
        #expect(recovery.missingFactors == [.hrv, .restingHeartRate])
        #expect(model.marker == "Sommeil seul")
        #expect(model.factors.map(\.isMissing) == [false, true, true])
    }
}
