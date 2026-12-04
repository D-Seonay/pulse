import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing
import TrainFeature

/// La FC de la montre vue du récap : un flux que le test alimente comme le fait le compte rendu de la montre.
private final class FakeHeartRates: WatchHeartRateSource {
    let stream: AsyncStream<WorkoutHeartRateSummary>
    let continuation: AsyncStream<WorkoutHeartRateSummary>.Continuation

    init() {
        (stream, continuation) = AsyncStream.makeStream()
    }

    func summaries(for sessionID: UUID) -> AsyncStream<WorkoutHeartRateSummary> { stream }
}

@MainActor
@Suite struct RecapHeartRateTests {
    private let end = LiveClock.date("2026-11-02T09:00")

    @Test func recapShowsTheWatchHeartRateWhenReported() async {
        let fixture = LiveFixture()
        let source = FakeHeartRates()
        let model = RecapModel(service: fixture.service, endedAt: end, sessionID: UUID(), heartRates: source)
        let observing = Task { await model.observeHeartRate() }
        // Le compte rendu arrive pendant que le récap est ouvert.
        source.continuation.yield(WorkoutHeartRateSummary(average: 117.6, max: 162))
        source.continuation.finish()
        await observing.value
        #expect(model.heartRateText == "FC moyenne 118 · max 162")
        #expect(model.heartRateSpokenText == "Fréquence cardiaque moyenne 118 battements par minute, maximale 162")
    }

    @Test func recapShowsNothingWithoutReport() async {
        let fixture = LiveFixture()
        let source = FakeHeartRates()
        source.continuation.finish()
        let model = RecapModel(service: fixture.service, endedAt: end, sessionID: UUID(), heartRates: source)
        await model.observeHeartRate()
        #expect(model.heartRate == nil && model.heartRateText == nil && model.heartRateSpokenText == nil)
        // Sans montre, rien à observer.
        let alone = RecapModel(service: fixture.service, endedAt: end)
        await alone.observeHeartRate()
        #expect(alone.heartRateText == nil)
    }

    @Test func heartRateSpokenLabel() {
        let both = WorkoutHeartRateSummary(average: 118, max: 162)
        #expect(HeartRateText.line(both) == "FC moyenne 118 · max 162")
        #expect(HeartRateText.spoken(both) == "Fréquence cardiaque moyenne 118 battements par minute, maximale 162")
        let one = WorkoutHeartRateSummary(average: 1, max: 162)
        #expect(HeartRateText.spoken(one) == "Fréquence cardiaque moyenne 1 battement par minute, maximale 162")
        let averageOnly = WorkoutHeartRateSummary(average: 118.4, max: nil)
        #expect(HeartRateText.line(averageOnly) == "FC moyenne 118")
        #expect(HeartRateText.spoken(averageOnly) == "Fréquence cardiaque moyenne 118 battements par minute")
        let maxOnly = WorkoutHeartRateSummary(average: nil, max: 162)
        #expect(HeartRateText.line(maxOnly) == "FC max 162")
        #expect(HeartRateText.spoken(maxOnly) == "Fréquence cardiaque maximale 162 battements par minute")
        let none = WorkoutHeartRateSummary(average: nil, max: nil)
        #expect(HeartRateText.line(none) == nil && HeartRateText.spoken(none) == nil)
    }
}
