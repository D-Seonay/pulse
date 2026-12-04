import Foundation
import PulseServices
import Testing

/// Les passations en attente, dans les préférences locales de l'iPhone (spec V2c §6).
struct WatchHandoffStoreTests {
    private let ended = TestClock.date("2026-11-02T08:55")

    @Test func userDefaultsStoreKeepsHandoffsAcrossInstances() throws {
        let suiteName = "fr.seonay.pulse.tests.watch-handoffs.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let first = WatchHandoff(sessionID: UUID(), endedAt: ended)
        let second = WatchHandoff(sessionID: UUID(), endedAt: ended.addingTimeInterval(60))
        let store = UserDefaultsWatchHandoffStore(suiteName: suiteName)
        store.add(first)
        store.add(second)
        // Une seconde passation pour la même séance remplace la première.
        store.add(WatchHandoff(sessionID: first.sessionID, endedAt: ended.addingTimeInterval(120)))
        let reopened = UserDefaultsWatchHandoffStore(suiteName: suiteName)
        #expect(Set(reopened.all().map(\.sessionID)) == [first.sessionID, second.sessionID])
        #expect(reopened.all().first { $0.sessionID == first.sessionID }?.endedAt == ended.addingTimeInterval(120))
        reopened.remove(first.sessionID)
        #expect(UserDefaultsWatchHandoffStore(suiteName: suiteName).all() == [second])
        #expect(UserDefaults(suiteName: suiteName)?.data(forKey: UserDefaultsWatchHandoffStore.key) != nil)
    }

    @Test func pendingWorkIsKeptAndOldEntriesStillDecode() throws {
        let suiteName = "fr.seonay.pulse.tests.watch-handoffs.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        // Une passation écrite sans les champs d'attente se relit sans eux.
        let sessionID = UUID()
        let old = "[{\"sessionID\":\"\(sessionID.uuidString)\",\"endedAt\":0}]"
        defaults.set(Data(old.utf8), forKey: UserDefaultsWatchHandoffStore.key)
        let store = UserDefaultsWatchHandoffStore(suiteName: suiteName)
        #expect(store.all() == [WatchHandoff(sessionID: sessionID, endedAt: Date(timeIntervalSinceReferenceDate: 0))])
        let pending = WatchHandoff(sessionID: sessionID, endedAt: ended, watchWorkoutID: UUID(), replacedWorkoutID: UUID())
        store.add(pending)
        #expect(UserDefaultsWatchHandoffStore(suiteName: suiteName).all() == [pending])
    }
}
