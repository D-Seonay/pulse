import Foundation
@testable import PulseWatchLink
import Testing

private let t0 = Date(timeIntervalSince1970: 1_794_700_000.123)
private let sessionID = UUID(uuid: (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16))
private let setID = UUID(uuid: (16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1))

private func sampleSet(name: String = "Développé couché") -> WatchSet {
    WatchSet(
        setID: setID, exerciseName: name, number: 2, count: 4, kind: .working, load: .external, tracksDuration: false,
        weightKg: 82.5, reps: 8, durationSeconds: nil, isEdited: true, incrementKg: 2.5,
        lastWeightKg: 80, lastReps: 8, lastDurationSeconds: nil
    )
}

private func sampleState(ending: WatchSessionEnding? = nil, name: String = "Développé couché") -> WatchSessionState {
    WatchSessionState(
        sessionID: sessionID, revision: t0, title: "Push A", startedAt: t0.addingTimeInterval(-1_800), lastActionAt: t0,
        current: sampleSet(name: name), rest: WatchRest(startedAt: t0, endsAt: t0.addingTimeInterval(90), nextSet: "Développé couché 3/4"),
        doneSets: 5, plannedSets: 16, weightUnit: .lb, ending: ending
    )
}

private func roundTrip(_ message: WatchMessage) throws -> WatchCodec.Decoded {
    WatchCodec.decode(try WatchCodec.encode(message))
}

@Test func everyMessageRoundTrips() throws {
    let running = WatchWorkoutStatus.running(beganAt: t0)
    let messages: [WatchMessage] = [
        .state(sampleState()),
        .state(sampleState(ending: .finished(endedAt: t0))),
        .state(sampleState(ending: .abandoned)),
        .state(WatchSessionState(
            sessionID: sessionID, revision: t0, title: "Push A", startedAt: t0, lastActionAt: t0, current: nil, rest: nil,
            doneSets: 16, plannedSets: 16, weightUnit: .kg, ending: nil
        )),
        .state(nil),
        .requestState(workout: .none),
        .requestState(workout: running),
        .command(.validate(setID: setID, weightKg: 82.5, reps: 8, durationSeconds: nil), workout: running),
        .command(.validate(setID: setID, weightKg: nil, reps: nil, durationSeconds: 45), workout: .none),
        .command(.restMinus30(restStartedAt: t0), workout: running),
        .command(.restPlus30(restStartedAt: t0), workout: .none),
        .command(.skipRest(restStartedAt: t0), workout: running),
        .workoutReport(WatchWorkoutReport(
            sessionID: sessionID, outcome: .saved(workoutID: setID), averageHeartRate: 118, maxHeartRate: 162
        )),
        .workoutReport(WatchWorkoutReport(sessionID: sessionID, outcome: .discarded, averageHeartRate: nil, maxHeartRate: nil)),
        .deleteWorkout(setID)
    ]
    for message in messages {
        #expect(try roundTrip(message) == .message(message))
    }
}

@Test func unknownVersionIsReported() throws {
    let data = Data(#"{"version":2,"message":{"anything":true}}"#.utf8)
    #expect(WatchCodec.decode(data) == .unsupportedVersion(2))
}

@Test func garbageIsUnreadable() {
    #expect(WatchCodec.decode(nil) == .unreadable)
    #expect(WatchCodec.decode(Data()) == .unreadable)
    #expect(WatchCodec.decode(Data(#"{"hello":"world"}"#.utf8)) == .unreadable)
    #expect(WatchCodec.decode(Data(#"{"version":1,"message":{"nope":{}}}"#.utf8)) == .unreadable)
}

/// Les dates reviennent à l'identique, sous la milliseconde comprise : l'iPhone reconnaît le repos visé par une commande au
/// `startedAt` exact qu'il a publié (`Date()` porte des fractions de microseconde).
@Test func datesRoundTripExactly() throws {
    var generator = SystemRandomNumberGenerator()
    for _ in 0..<10_000 {
        let date = Date(timeIntervalSinceReferenceDate: 815_000_000 + Double.random(in: 0..<86_400, using: &generator))
        let message = WatchMessage.command(.skipRest(restStartedAt: date), workout: .running(beganAt: date))
        #expect(try roundTrip(message) == .message(message), "\(date.timeIntervalSinceReferenceDate)")
    }
    let state = sampleState()
    #expect(try roundTrip(.state(state)) == .message(.state(state)))
}

@Test func stateStaysSmall() throws {
    let data = try WatchCodec.encode(.state(sampleState(name: String(repeating: "é", count: 60))))
    #expect(data.count < 2_048)
}
