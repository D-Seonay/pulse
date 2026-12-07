import PulseServices
import Testing

struct WeightGoalTests {
    @Test func noGoalWithoutATargetOrATrend() {
        #expect(WeightGoal(targetKg: nil, currentKg: 80) == nil)
        #expect(WeightGoal(targetKg: 75, currentKg: nil) == nil)
        #expect(WeightGoal(targetKg: .nan, currentKg: 80) == nil)
    }

    @Test func aboveTheTargetIsWeightToLose() throws {
        let goal = try #require(WeightGoal(targetKg: 75, currentKg: 78.2))
        #expect(goal.direction == .lose && !goal.isReached)
        #expect(abs(goal.remainingKg - 3.2) < 0.0001)
    }

    @Test func belowTheTargetIsWeightToGain() throws {
        let goal = try #require(WeightGoal(targetKg: 70, currentKg: 66.5))
        #expect(goal.direction == .gain && goal.remainingKg == 3.5 && !goal.isReached)
    }

    /// Moins d'un demi-kilo d'écart, dans un sens ou dans l'autre : atteint.
    @Test func withinHalfAKiloIsReached() throws {
        #expect(try #require(WeightGoal(targetKg: 75, currentKg: 75.4)).isReached)
        #expect(try #require(WeightGoal(targetKg: 75, currentKg: 74.6)).isReached)
        #expect(try !#require(WeightGoal(targetKg: 75, currentKg: 75.5)).isReached)
    }
}
