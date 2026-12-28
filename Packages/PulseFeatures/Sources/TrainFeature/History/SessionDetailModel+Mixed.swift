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
    /// The recap of a mixed session, compared with the last mixed session of the same day started before it; `nil` for any
    /// other session. A session is mixed when the mixed flow saved it: every set is the step of its day's circuit at its order
    /// (`MixedSessionShape.matches`). A strength session of the same day (past session, older app version) shows its sets.
    /// When the day no longer resolves (its program was deleted), the session keeps a recap rebuilt from its sets only if it
    /// looks saved by the mixed flow (`MixedSessionShape.looksMixed`).
    func makeMixedRecap(of session: WorkoutSession?) async -> MixedRecap? {
        guard let session, let dayID = session.routineDayID, session.kind == .strength,
              let programs = try? await environment.programs.programs(includeArchived: true) else { return nil }
        if let day = programs.lazy.flatMap(\.days).first(where: { $0.id == dayID }) {
            guard let circuit = day.mixedCircuit, MixedSessionShape.matches(session, circuit: circuit) else { return nil }
            let previous = await previousSession(of: session, dayID: dayID) { MixedSessionShape.matches($0, circuit: circuit) }
            return MixedRecap.make(session: session, circuit: circuit, previous: previous)
        }
        guard MixedSessionShape.looksMixed(session) else { return nil }
        let previous = await previousSession(of: session, dayID: dayID, where: MixedSessionShape.looksMixed)
        return MixedRecap.make(session: session, previous: previous)
    }

    /// The most recent completed session of the day started before `session` that `isReference` accepts, with its sets.
    private func previousSession(of session: WorkoutSession, dayID: UUID,
                                 where isReference: (WorkoutSession) -> Bool) async -> WorkoutSession? {
        guard let headers = try? await environment.workouts.sessionHeaders(from: .distantPast, to: session.startedAt) else {
            return nil
        }
        for header in headers.reversed() where header.routineDayID == dayID && header.status == .completed && header.id != session.id {
            if let candidate = try? await environment.workouts.session(id: header.id), isReference(candidate) { return candidate }
        }
        return nil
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

    /// « Temps total »; « Temps des étapes faites » when the session was stopped, or its circuit is no longer known: the
    /// total then only counts the completed steps, while the header's duration includes the unfinished one.
    var mixedTotalTitle: String {
        mixedRecap?.isStopped == false ? String(localized: "Temps total", bundle: .module)
            : String(localized: "Temps des étapes faites", bundle: .module)
    }

    /// True when the recap spans several rounds: the rows are grouped by round.
    var mixedShowsRounds: Bool {
        mixedRecap?.rows.contains { $0.position.round > 1 } ?? false
    }
}
