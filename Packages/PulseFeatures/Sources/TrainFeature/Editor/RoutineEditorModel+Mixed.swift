import Foundation
import PulseDomain
import PulseServices

/// One step of a mixed day as the routine editor lists it, read-only.
public struct RoutineEditorMixedStep: Identifiable, Equatable, Sendable {
    /// The index in the unrolled circuit.
    public var id: Int
    public var round: Int
    /// The step opens its round: the editor writes the round title above it.
    public var isFirstOfRound: Bool
    public var name: String
    /// « 1 km », « 50 m · 102 kg », « 100 rép. · 6 kg ».
    public var detail: String
}

extension RoutineEditorModel {
    /// True for a mixed day: only its name can be changed here.
    public var isMixed: Bool { day.isMixed }

    /// Every step of the mixed day, round by round; empty for any other routine.
    public var mixedSteps: [RoutineEditorMixedStep] {
        (day.mixedCircuit?.sequence ?? []).enumerated().map { index, position in
            RoutineEditorMixedStep(id: index, round: position.round, isFirstOfRound: position.index == 0,
                                   name: name(of: .content(id: position.step.exerciseID)), detail: MixedText.detail(position.step))
        }
    }

    /// True when the mixed day has several rounds: the steps are grouped by round.
    public var mixedShowsRounds: Bool {
        (day.mixedCircuit?.rounds ?? 0) > 1
    }
}
