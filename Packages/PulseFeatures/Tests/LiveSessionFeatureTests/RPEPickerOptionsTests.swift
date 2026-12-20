@testable import LiveSessionFeature
import Testing

/// Les cases du RPE par série : hors de `LiveSessionTextTests`, qui touche la limite de longueur de SwiftLint.
@Suite struct RPEPickerOptionsTests {
    /// Sur le fil principal : `RPEPicker.options` y est isolé, et le lire ailleurs fait planter le processus de test.
    @MainActor @Test func nineValuesThenClearWithTheirIdentifiers() {
        // Neuf valeurs puis « — », avec les identifiants que les tests d'interface touchent.
        #expect(RPEPicker.options.count == 10)
        #expect(RPEPicker.options[3].identifier == "live.rpe.7,5")
        #expect(RPEPicker.options.last?.value == .clear)
        #expect(RPEPicker.options.last?.identifier == "live.rpe.clear")
    }
}
