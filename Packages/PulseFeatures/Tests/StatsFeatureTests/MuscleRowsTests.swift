import Foundation
import PulseContent
import PulseDomain
import PulseServices
@testable import StatsFeature
import Testing

/// La liste « Séries par muscle » et la ligne des peu sollicités : tous les muscles travaillés, triés, ceux des groupes
/// délaissés signalés ; la règle « délaissé » reste celle de `MuscleStats`.
struct MuscleRowsTests {
    private func rows(_ weights: [Muscle: Double], neglected: [NeglectedGroup] = []) -> [MuscleRow] {
        MuscleRows.rows(weights: weights, neglected: neglected)
    }

    @Test func everyWorkedMuscleIsListedFromMostToLeast() {
        let list = rows([.abs: 6, .lats: 24, .biceps: 24, .quads: 12])
        // À égalité, l'ordre de `Muscle.allCases` : grands dorsaux avant biceps.
        #expect(list.map(\.muscle) == [.lats, .biceps, .quads, .abs])
        #expect(list.map(\.fraction) == [1, 1, 0.5, 0.25])
        #expect(list.allSatisfy { !$0.isLow })
    }

    @Test func musclesOfANeglectedGroupStayInTheListAndAreFlagged() {
        let chest = NeglectedGroup(group: .chest, weeklySets: 3, muscles: [MuscleLoad(muscle: .chest, sets: 12)])
        let list = rows([.lats: 24, .chest: 12, .sideDelts: 12], neglected: [chest])
        #expect(list.map(\.muscle) == [.lats, .chest, .sideDelts])
        #expect(list.map(\.isLow) == [false, true, false])
    }

    /// Un groupe délaissé sans aucune série garde ses muscles dans la liste, à zéro.
    @Test func aGroupWithoutAnySetIsListedAtZero() {
        let core = NeglectedGroup(group: .core, weeklySets: 0, muscles: [])
        let list = rows([.lats: 10], neglected: [core])
        #expect(list.map(\.muscle) == [.lats, .abs, .obliques])
        #expect(list.map(\.sets) == [10, 0, 0])
        #expect(list.map(\.fraction) == [1, 0, 0])
        #expect(list.map(\.isLow) == [false, true, true])
    }

    @Test func noRowWithoutSetsNorNeglectedGroup() {
        #expect(rows([:]).isEmpty)
        #expect(MuscleRows.lowNames([]) == nil)
        #expect(MuscleRows.lowSentence([], period: .month) == nil)
    }

    @Test func oneCalmSentenceNamesTheUnderworkedMuscles() {
        let chest = NeglectedGroup(group: .chest, weeklySets: 3, muscles: [MuscleLoad(muscle: .chest, sets: 12)])
        let core = NeglectedGroup(group: .core, weeklySets: 3, muscles: [MuscleLoad(muscle: .abs, sets: 12)])
        #expect(MuscleRows.lowSentence([chest, core], period: .month) == "Peu sollicités sur 30 jours : pectoraux et abdominaux.")
        #expect(MuscleRows.lowSentence([chest], period: .year) == "Peu sollicités sur 1 an : pectoraux.")
        // Un groupe sans série se nomme lui-même.
        let legs = NeglectedGroup(group: .legs, weeklySets: 0, muscles: [])
        #expect(MuscleRows.lowSentence([legs, chest, core], period: .quarter)
            == "Peu sollicités sur 90 jours : jambes, pectoraux et abdominaux.")
    }

    /// VoiceOver ne dépend pas de la couleur de la barre : « peu sollicité » est dit.
    @Test func rowIsSpokenWithoutTheColour() {
        #expect(MuscleRows.spoken(MuscleRow(muscle: .chest, sets: 12, fraction: 0.5, isLow: true)) == "Pectoraux, 12 séries, peu sollicité")
        #expect(MuscleRows.spoken(MuscleRow(muscle: .lats, sets: 24, fraction: 1, isLow: false)) == "Grands dorsaux, 24 séries")
    }
}
