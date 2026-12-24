import Foundation
import PulseDomain
import Testing

/// What a tracking start does to the background session (#279): a GPS restart mid-run, often with the screen locked, keeps the
/// session that holds the run instead of creating one that iOS would not activate outside the foreground.
@Suite struct RunBackgroundSessionTests {
    @Test func aRestartDuringARunKeepsTheSessionHoldingIt() {
        #expect(RunBackgroundSessionStep.onStart(hasSession: true, keepsRunningInBackground: true) == .keep)
    }

    @Test func theFirstStartOfARunCreatesTheSession() {
        #expect(RunBackgroundSessionStep.onStart(hasSession: false, keepsRunningInBackground: true) == .create)
    }

    /// The start preview never keeps the location arrow: a session left open is closed.
    @Test func thePreviewEndsALeftoverSessionAndNeverCreatesOne() {
        #expect(RunBackgroundSessionStep.onStart(hasSession: true, keepsRunningInBackground: false) == .end)
        #expect(RunBackgroundSessionStep.onStart(hasSession: false, keepsRunningInBackground: false) == .none)
    }
}
