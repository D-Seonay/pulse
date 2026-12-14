import Foundation
@testable import Pulse
import PulseDomain
import PulseLiveActivity
import Testing
import WidgetFeature

/// Le bloc en cours d'un fractionné passe à plat dans l'état de la Live Activity de course, et le widget le relit tel quel.
@Suite struct RunActivityControllerTests {
    private static let start = Date(timeIntervalSince1970: 1_793_000_000)

    private func state(interval: RunActivityInterval?, isPaused: Bool = false) -> RunActivityState {
        RunActivityState(sessionID: UUID(), title: "Fractionné", timerStart: isPaused ? nil : Self.start, frozenElapsedSeconds: 600,
                         distanceMeters: 2_000, averagePaceSecondsPerKm: 300, isPaused: isPaused, interval: interval)
    }

    @Test func intervalBlockBecomesTheFlatActivityFields() {
        let endsAt = Self.start.addingTimeInterval(690)
        let interval = RunActivityInterval(block: IntervalBlock(kind: .recovery, repetition: 3, length: .seconds(90)), repetitions: 8,
                                           endsAt: endsAt)
        let content = RunActivityController.contentState(for: state(interval: interval))
        #expect(content.intervalKind == "recovery" && content.intervalRepetition == 3 && content.intervalRepetitions == 8)
        #expect(content.intervalSeconds == 90 && content.intervalMeters == nil && content.intervalEndsAt == endsAt)
        let fields = RunActivityIntervalFields(kind: content.intervalKind, repetition: content.intervalRepetition,
                                               repetitions: content.intervalRepetitions, seconds: content.intervalSeconds,
                                               meters: content.intervalMeters, endsAt: content.intervalEndsAt)
        #expect(fields.interval(isPaused: content.isPaused) == interval)
    }

    /// Issue #206 : la date de péremption de l'état devient celle du contenu ActivityKit ; en pause, aucune.
    @Test func staleDateFollowsTheState() {
        var running = state(interval: nil)
        running.staleDate = Self.start.addingTimeInterval(120)
        #expect(RunActivityController.content(for: running).staleDate == Self.start.addingTimeInterval(120))
        #expect(RunActivityController.content(for: state(interval: nil, isPaused: true)).staleDate == nil)
    }

    @Test func freeRunLeavesTheIntervalFieldsEmpty() {
        let content = RunActivityController.contentState(for: state(interval: nil))
        #expect(content.intervalKind == nil && content.intervalRepetition == nil && content.intervalRepetitions == nil)
        #expect(content.intervalSeconds == nil && content.intervalMeters == nil && content.intervalEndsAt == nil)
    }
}
