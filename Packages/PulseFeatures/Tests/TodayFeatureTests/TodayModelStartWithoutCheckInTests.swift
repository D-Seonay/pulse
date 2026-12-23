import CheckInFeature
import Foundation
import PulseDomain
import PulseServices
import Testing
@testable import TodayFeature

/// « Démarrer sans check-in »: today's check-in is not a required step before the session.
@MainActor
struct TodayModelStartWithoutCheckInTests {
    /// While today's check-in waits, « Démarrer sans check-in » and the « Séance du jour » control launch the planned
    /// session, without adjustment: what the Session tab launches without a score (`SessionLaunch.routine` with `recovery: nil`).
    @Test func theCheckInDoesNotBlockTheStart() async throws {
        let fixture = TodayFixture(scenario: .threeNights)
        let program = try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        guard case .needsCheckIn = model.score else {
            Issue.record("Un check-in était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(model.canStartWithoutCheckIn)
        let launch = try #require(model.shownSessionLaunch())
        let planned = try #require(model.session?.originalDay)
        #expect(launch == SessionLaunch.routine(planned, programID: program.id, recovery: nil, originalChosen: false,
                                                profile: try await fixture.profiles.load()))
        #expect(launch.day == planned && launch.applied.isEmpty && launch.refused.isEmpty)

        // Once the check-in is done, « Démarrer » becomes the session button again, adjusted by the estimated score.
        model.checkIn.selection = [.sleep: 3, .pain: 3, .motivation: 3]
        await model.submitCheckIn()
        #expect(!model.canStartWithoutCheckIn)
        #expect(model.shownSessionLaunch() != nil)
    }

    /// On a rest day, the check-in waits with nothing to start.
    @Test func nothingStartsWithoutCheckInOnARestDay() async throws {
        let fixture = TodayFixture(scenario: .threeNights, at: "2026-11-03T08:00")
        try await fixture.adopt("ppl-3")
        let model = fixture.makeModel()
        await model.refresh()
        guard case .needsCheckIn = model.score else {
            Issue.record("Un check-in était attendu, obtenu \(String(describing: model.score))")
            return
        }
        #expect(!model.canStartWithoutCheckIn)
        #expect(model.shownSessionLaunch() == nil)
    }
}
