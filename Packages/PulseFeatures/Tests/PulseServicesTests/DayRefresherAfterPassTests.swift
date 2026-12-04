import Foundation
import PulseServices
import Synchronization
import Testing

/// Ce qui suit chaque passage du jour : le rattrapage des passations de la montre (spec V2c §5.6).
struct DayRefresherAfterPassTests {
    /// Le rattrapage des passations de la montre suit chaque passage, au premier plan comme en arrière-plan, onboarding terminé
    /// ou non (spec V2c §5.6), hors de la file : il peut relancer un passage sans l'attendre.
    @Test func afterPassFollowsEveryPassOutsideTheQueue() async throws {
        let passes = Mutex(0)
        let holder = Mutex<DayRefresher?>(nil)
        let fixture = RefresherFixture(scenario: .goodNight) {
            let count = passes.withLock { count in
                count += 1
                return count
            }
            // Dans la file, ce passage imbriqué attendrait la fin de celui-ci, qui l'attend : il ne finirait jamais.
            if count == 1, let refresher = holder.withLock({ $0 }) { _ = await refresher.refresh(origin: .background) }
        }
        holder.withLock { $0 = fixture.refresher }

        _ = await fixture.refresher.refresh(origin: .background)
        #expect(passes.withLock { $0 } == 2)

        try await fixture.adopt()
        _ = await fixture.refresher.refresh(origin: .foreground)
        #expect(passes.withLock { $0 } == 3)
    }
}
