import Foundation
import PulseDomain
import Testing
@testable import WidgetFeature

/// The weight unit shared with the widgets: kilograms by default, rewritten only when it changes, erased with the
/// data.
struct WidgetUnitsStoreTests {
    /// A fresh suite per test, emptied at the end: never the app group preferences.
    private func withStore(_ body: (WidgetUnitsStore, UserDefaults) throws -> Void) rethrows {
        let suiteName = "fr.seonay.pulse.tests.widget-units.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Suite de préférences indisponible")
            return
        }
        try body(WidgetUnitsStore(suiteName: suiteName), defaults)
    }

    @Test func nothingWrittenReadsKilograms() {
        withStore { store, _ in
            #expect(store.read() == .kg)
        }
    }

    @Test func writingReportsOnlyAChange() {
        withStore { store, _ in
            #expect(store.write(.lb))
            #expect(store.read() == .lb)
            #expect(!store.write(.lb))
            #expect(store.write(.kg))
            #expect(store.read() == .kg)
        }
    }

    @Test func clearingGoesBackToKilogramsAndAnUnknownValueReadsKilograms() {
        withStore { store, defaults in
            store.write(.lb)
            store.clear()
            #expect(store.read() == .kg)
            defaults.set("stone", forKey: WidgetUnitsStore.key)
            #expect(store.read() == .kg)
        }
    }
}
