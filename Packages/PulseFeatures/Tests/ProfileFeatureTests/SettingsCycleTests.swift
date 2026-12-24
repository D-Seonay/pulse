import Foundation
@testable import ProfileFeature
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// A cycle source: no period noted, and an access request that succeeds or fails.
private struct CycleSource: HealthCycleSource {
    struct Failure: Error {}
    var fails = false

    func requestMenstrualFlowAuthorization() async throws {
        if fails { throw Failure() }
    }

    func menstrualFlowDays(from: Date, to: Date) async throws -> [Date] { [] }
}

/// « Tenir compte de mon cycle » in Settings (#243).
extension SettingsModelTests {
    private func cycle(fails: Bool = false, enabled: Bool = false) -> CycleTracking {
        CycleTracking(store: InMemoryCyclePreferenceStore(considersCycle: enabled), source: CycleSource(fails: fails),
                      calendar: ProfileTestClock.calendar)
    }

    @Test func cycleIsOffByDefaultAndOnlyOfferedWithItsService() async throws {
        _ = try await storeProfile()
        let offered = SettingsModel(environment: environment(cycle: cycle())) { _ in }
        await offered.load()
        #expect(offered.considersCycle == false)
        #expect(offered.cycleReading == nil)

        let absent = SettingsModel(environment: environment()) { _ in }
        await absent.load()
        #expect(absent.considersCycle == nil)
    }

    /// Turned on: the access request goes through, the row says no period is read (read denied or nothing noted), and the day
    /// is reread so the score follows.
    @Test func turningTheCycleOnAsksThenRereadsTheDay() async throws {
        _ = try await storeProfile()
        let refreshes = Mutex(0)
        let model = SettingsModel(environment: environment(refreshHealth: { refreshes.withLock { $0 += 1 } },
                                                           cycle: cycle())) { _ in }
        await model.load()

        await model.setConsidersCycle(true)

        #expect(model.considersCycle == true && !model.isChangingCycle && model.errorMessage == nil)
        #expect(model.cycleReading == .noData)
        #expect(refreshes.withLock { $0 } == 1)

        await model.setConsidersCycle(false)
        #expect(model.considersCycle == false && model.cycleReading == nil)
        #expect(refreshes.withLock { $0 } == 2)
    }

    @Test func aFailedCycleRequestSaysSoAndStaysOff() async throws {
        _ = try await storeProfile()
        let model = SettingsModel(environment: environment(cycle: cycle(fails: true))) { _ in }
        await model.load()

        await model.setConsidersCycle(true)

        #expect(model.considersCycle == false)
        #expect(model.errorMessage == "Pulse n'a pas pu accéder à Apple Santé.")
    }

    @Test func cycleReadingsAreWrittenSoberly() {
        let calendar = ProfileTestClock.calendar
        let today = ProfileTestClock.date(2026, 12, 8, hour: 9)
        let start = ProfileTestClock.date(2026, 11, 18, hour: 0)
        #expect(CycleSettingsText.reading(.lastPeriod(start: start, estimatesPhase: true), calendar: calendar, today: today).text
            == "Dernières règles lues le 18 nov.")
        #expect(CycleSettingsText.reading(.noData, calendar: calendar, today: today).text.hasPrefix("Aucune règle lue"))
    }
}
