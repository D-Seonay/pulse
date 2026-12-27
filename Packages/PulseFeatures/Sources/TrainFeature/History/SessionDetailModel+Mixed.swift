import Foundation
import PulseDomain
import PulseServices

/// One step of a mixed session as the detail screen writes it: its split and its signed difference from the previous session
/// of the same day.
struct MixedRecapLine: Identifiable, Equatable {
    var round: Int
    /// The index of the step in its round (`MixedStepPosition.index`).
    var index: Int
    /// The step is the first of its round: the screen writes the round title above it.
    var isFirstOfRound: Bool
    var name: String
    /// « 1 km », « 100 rép. · 6 kg ».
    var target: String
    var time: String
    var spokenTime: String
    /// « −0:12 » (faster), « +0:08 » (slower); `nil` without the same step last time.
    var deltaText: String?
    var deltaSpoken: String?
    /// Negative when faster.
    var deltaSeconds: Double?
    var id: String { "\(round)-\(index)" }
}

extension SessionDetailModel {
    /// The recap of a mixed session (a `.strength` session of a routine day that has a circuit), compared with the last completed
    /// session of the same day started before it; `nil` for any other session.
    func makeMixedRecap(of session: WorkoutSession?) async -> MixedRecap? {
        guard let session, let dayID = session.routineDayID, session.kind == .strength,
              let programs = try? await environment.programs.programs(includeArchived: true),
              let circuit = programs.lazy.flatMap(\.days).first(where: { $0.id == dayID })?.mixedCircuit else { return nil }
        return MixedRecap.make(session: session, circuit: circuit, previous: await previousSession(of: session, dayID: dayID))
    }

    /// The most recent completed session of the day started before `session`, with its sets.
    private func previousSession(of session: WorkoutSession, dayID: UUID) async -> WorkoutSession? {
        guard let headers = try? await environment.workouts.sessionHeaders(from: .distantPast, to: session.startedAt),
              let header = headers.last(where: { $0.routineDayID == dayID && $0.status == .completed && $0.id != session.id })
        else { return nil }
        return try? await environment.workouts.session(id: header.id)
    }

    /// The rows of the recap, with the names of the exercises and the times written and said.
    var mixedLines: [MixedRecapLine] {
        (mixedRecap?.rows ?? []).map { row in
            let step = row.position.step
            let name = directory.name(of: .content(id: step.exerciseID), fallback: step.exerciseID)
            return MixedRecapLine(
                round: row.position.round, index: row.position.index, isFirstOfRound: row.position.index == 0, name: name,
                target: MixedText.detail(step),
                time: MixedDetailText.clock(seconds: row.seconds), spokenTime: MixedDetailText.spokenClock(seconds: row.seconds),
                deltaText: MixedDetailText.delta(row.deltaSeconds), deltaSpoken: MixedDetailText.deltaSpoken(row.deltaSeconds),
                deltaSeconds: row.deltaSeconds)
        }
    }

    /// True when the recap spans several rounds: the rows are grouped by round.
    var mixedShowsRounds: Bool {
        mixedRecap?.rows.contains { $0.position.round > 1 } ?? false
    }
}
