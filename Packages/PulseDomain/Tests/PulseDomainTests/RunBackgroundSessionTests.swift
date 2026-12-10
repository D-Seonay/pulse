import Foundation
import PulseDomain
import Testing

/// Ce qu'un départ du suivi fait de la session d'arrière-plan (#279) : une relance du GPS en pleine course, souvent écran
/// verrouillé, garde la session qui tient la course au lieu d'en créer une qu'iOS n'activerait pas hors du premier plan.
@Suite struct RunBackgroundSessionTests {
    @Test func aRestartDuringARunKeepsTheSessionHoldingIt() {
        #expect(RunBackgroundSessionStep.onStart(hasSession: true, keepsRunningInBackground: true) == .keep)
    }

    @Test func theFirstStartOfARunCreatesTheSession() {
        #expect(RunBackgroundSessionStep.onStart(hasSession: false, keepsRunningInBackground: true) == .create)
    }

    /// L'aperçu du départ ne garde jamais la flèche de localisation : une session restée ouverte est fermée.
    @Test func thePreviewEndsALeftoverSessionAndNeverCreatesOne() {
        #expect(RunBackgroundSessionStep.onStart(hasSession: true, keepsRunningInBackground: false) == .end)
        #expect(RunBackgroundSessionStep.onStart(hasSession: false, keepsRunningInBackground: false) == .none)
    }
}
