import Foundation
import PulseDomain
import Testing
@testable import WidgetFeature

/// The mood shared with the widgets: Ivory by default, rewritten only when it changes, erased with the data.
struct WidgetThemeStoreTests {
    /// A fresh suite per test, emptied at the end: never the app group preferences.
    private func withStore(_ body: (WidgetThemeStore, UserDefaults) throws -> Void) rethrows {
        let suiteName = "fr.seonay.pulse.tests.widget-theme.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Suite de préférences indisponible")
            return
        }
        try body(WidgetThemeStore(suiteName: suiteName), defaults)
    }

    @Test func nothingWrittenReadsIvory() {
        withStore { store, _ in
            #expect(store.read() == .amber)
        }
    }

    @Test func writingReportsOnlyAChange() {
        withStore { store, _ in
            #expect(store.write(.amethyst))
            #expect(store.read() == .amethyst)
            #expect(!store.write(.amethyst))
            #expect(store.write(.amber))
            #expect(store.read() == .amber)
        }
    }

    @Test func clearingGoesBackToIvory() {
        withStore { store, _ in
            store.write(.amethyst)
            store.clear()
            #expect(store.read() == .amber)
        }
    }

    /// The appearance (issue #185): Light with no value written, rewritten only when it changes, erased with the data.
    @Test func appearanceDefaultsToLightAndIsRewrittenOnlyWhenItChanges() {
        withStore { store, defaults in
            #expect(store.readAppearance() == .light)
            #expect(store.write(Appearance.system))
            #expect(store.readAppearance() == .system)
            #expect(!store.write(Appearance.system))
            #expect(store.read() == .amber, "L'apparence ne touche pas l'ambiance")
            defaults.set("sépia", forKey: WidgetThemeStore.appearanceKey)
            #expect(store.readAppearance() == .light)
            store.write(Appearance.dark)
            store.clear()
            #expect(store.readAppearance() == .light)
        }
    }

    @Test func anUnknownValueReadsIvory() {
        withStore { store, defaults in
            defaults.set("sépia", forKey: WidgetThemeStore.key)
            #expect(store.read() == .amber)
            // An unknown value is not the requested mood: writing it replaces it.
            #expect(store.write(.amber))
        }
    }
}
