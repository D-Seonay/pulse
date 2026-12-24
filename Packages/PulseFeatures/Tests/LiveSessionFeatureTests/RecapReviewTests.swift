import Foundation
@testable import LiveSessionFeature
import PulseDomain
import PulseServices
import Testing

/// The sets of the first exercise validated in order, at the given RPE.
@MainActor
private func validateBench(_ model: LiveSessionModel, rpes: [Double?]) async {
    for (index, rpe) in rpes.enumerated() {
        let set = model.session.exercises[0].sets[index]
        await model.tap(set: set.id)
        if let rpe { await model.setRPE(rpe, set: set.id) }
    }
}

/// Four Pulse sessions finished before today's session, without bench: today's session will be the 5th.
@MainActor
private func seedFourSessions(_ fixture: LiveFixture) async throws {
    for day in ["2026-10-05T08:00", "2026-10-12T08:00", "2026-10-19T08:00", "2026-10-26T08:00"] {
        let date = LiveClock.date(day)
        try await fixture.workouts.save(WorkoutSession(startedAt: date, kind: .strength, source: .pulse, status: .completed,
                                                       title: "Jambes", createdAt: date, updatedAt: date))
    }
}

@MainActor @Test func aFirstSessionWithoutRecordAsksForNoReview() async throws {
    let fixture = LiveFixture()
    let store = InMemoryReviewRequestStore()
    let live = try await fixture.startedModel(LiveFixture.plankLaunch)
    await validateBench(live, rpes: [8])
    let model = RecapModel(service: fixture.service, endedAt: LiveClock.date("2026-11-02T08:50"),
                           reviewPrompt: ReviewPrompt(store: store, appVersion: "1.0.4"))
    await model.load()
    #expect(model.recap?.beatenRecords.isEmpty == true)
    #expect(await model.save())
    #expect(!model.shouldRequestReview)
    #expect(store.lastRequestedVersion == nil)
}

@MainActor @Test func theFifthSessionAsksForAReviewOncePerVersion() async throws {
    let fixture = LiveFixture()
    try await seedFourSessions(fixture)
    let store = InMemoryReviewRequestStore()
    let live = try await fixture.startedModel(LiveFixture.plankLaunch)
    await validateBench(live, rpes: [8])
    let model = RecapModel(service: fixture.service, endedAt: LiveClock.date("2026-11-02T08:50"),
                           reviewPrompt: ReviewPrompt(store: store, appVersion: "1.0.4"))
    #expect(!model.shouldRequestReview)
    await model.load()
    #expect(await model.save())
    #expect(model.shouldRequestReview)
    #expect(store.lastRequestedVersion == "1.0.4")

    // Already asked for 1.0.4: the next session does not ask again.
    let next = LiveFixture()
    try await seedFourSessions(next)
    let again = try await next.startedModel(LiveFixture.plankLaunch)
    await validateBench(again, rpes: [8])
    let repeated = RecapModel(service: next.service, endedAt: LiveClock.date("2026-11-02T08:50"),
                              reviewPrompt: ReviewPrompt(store: store, appVersion: "1.0.4"))
    await repeated.load()
    #expect(await repeated.save())
    #expect(!repeated.shouldRequestReview)
}

@MainActor @Test func aWantedReviewIsHandedToTheScreenThatStays() async throws {
    // The request does not start from the recap, which closes: the rest flags it before closing the session.
    let fixture = LiveFixture()
    try await seedFourSessions(fixture)
    var environment = fixture.environment
    environment.reviewPrompt = ReviewPrompt(store: InMemoryReviewRequestStore(), appVersion: "1.0.4")
    let session = try await fixture.service.start(LiveFixture.plankLaunch)
    let live = LiveSessionModel(session: session, environment: environment, haptics: fixture.haptics.haptics)
    await validateBench(live, rpes: [8])
    var wanted = 0
    var finished = 0
    let flow = FinishFlowModel(live: live, onFinished: { finished += 1 }, onReviewWanted: { wanted += 1 })
    await flow.finishTapped()
    await flow.confirm()?.value
    let recap = try #require(flow.recap)
    #expect(await recap.save())
    flow.recapSaved()
    #expect(wanted == 1 && finished == 1)
}
