import Foundation
@testable import ProfileFeature
import PulseDomain
import PulseServices
import Synchronization
import Testing

/// Une source de règles : aucune règle notée, et une demande d'accès qui réussit ou échoue.
private struct CycleSource: HealthCycleSource {
    struct Failure: Error {}
    var fails = false

    func requestMenstrualFlowAuthorization() async throws {
        if fails { throw Failure() }
    }

    func menstrualFlowDays(from: Date, to: Date) async throws -> [Date] { [] }
}

/// « Tenir compte de mon cycle » dans les Paramètres (#243).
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

    /// Allumé : la demande d'accès passe, la ligne dit qu'aucune règle n'est lue (lecture refusée ou rien de noté), et le jour se
    /// relit pour que le score suive.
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
