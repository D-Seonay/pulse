@testable import PulseDesignSystem
import Testing

/// Le balayage de la grille de l'année : une vague qui fait grandir les colonnes de gauche à droite.
struct YearDotGridTests {
    @Test func theSweepGoesFromNothingToEverything() {
        #expect(YearDotGrid.revealScale(column: 0, columns: 53, reveal: 0) == 0)
        #expect(YearDotGrid.revealScale(column: 52, columns: 53, reveal: 0) == 0)
        for column in [0, 26, 52] {
            #expect(YearDotGrid.revealScale(column: column, columns: 53, reveal: 1) == 1)
        }
    }

    @Test func theLeftColumnsGrowFirst() {
        let left = YearDotGrid.revealScale(column: 2, columns: 53, reveal: 0.3)
        let middle = YearDotGrid.revealScale(column: 15, columns: 53, reveal: 0.3)
        let right = YearDotGrid.revealScale(column: 40, columns: 53, reveal: 0.3)
        #expect(left == 1)
        #expect(middle > 0 && middle < 1)
        #expect(right == 0)
    }
}
