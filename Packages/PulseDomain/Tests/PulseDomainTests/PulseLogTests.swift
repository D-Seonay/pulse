import Foundation
import os
@testable import PulseDomain
import Testing

private struct Boom: Error {}

@Suite("PulseLog")
struct PulseLogTests {
    private let log = PulseLog.logger("tests")

    @Test("attempt returns the value when nothing fails")
    func attemptReturnsValue() {
        #expect(log.attempt("lecture") { 42 } == 42)
    }

    @Test("attempt returns nil after an error, like try?")
    func attemptSwallowsError() {
        let value: Int? = log.attempt("lecture") { throw Boom() }
        #expect(value == nil)
    }

    @Test("the subsystem falls back to the app identifier outside a bundle")
    func subsystemFallback() {
        #expect(!PulseLog.subsystem.isEmpty)
        #expect(PulseLog.fallbackSubsystem == "fr.seonay.pulse")
    }
}
