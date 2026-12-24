import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// 45 lb bar, 2.5 lb plates: feasible loads go from 5 lb to 5 lb. Everything is stored in kilograms, and a load that went
/// through `nearestLoad` or `floorLoad` is rounded to the hundredth (150 lb: 68.04 kg for 68.0389), hence issue #196.
struct PlateRoundingPoundsTests {
    private static let units = PulseUnits(weightUnit: .lb, measurementSystem: .us)
    private static let feasiblePounds = Array(stride(from: 45.0, through: 400, by: 5))

    private static func kilograms(_ pounds: Double) -> Double { units.kilograms(displayed: pounds) }
    private static func pounds(_ kilograms: Double) -> Double { units.displayedWeight(kilograms: kilograms) }

    private let bar = WeightRounding.plates(barKg: kilograms(45), smallestPlateKg: kilograms(2.5))

    /// Feasible loads as they can be stored: exact (typed on the keyboard) or to the hundredth of a kilogram.
    private func storedLoads(_ pounds: Double) -> [Double] {
        let exact = Self.kilograms(pounds)
        return [exact, PlateRounding.cents(exact)]
    }

    private func isClose(_ kilograms: Double, toPounds expected: Double) -> Bool {
        abs(Self.pounds(kilograms) - expected) < 0.001
    }

    /// For a load rounded to the hundredth of a kilogram: a half-hundredth is 0.011 lb.
    private func isCloseToTheCent(_ kilograms: Double, toPounds expected: Double) -> Bool {
        abs(Self.pounds(kilograms) - expected) < 0.012
    }

    @Test(arguments: feasiblePounds)
    func aFivePoundRaiseAddsFivePounds(pounds: Double) {
        for stored in storedLoads(pounds) {
            let next = PlateRounding.nextLoad(after: stored, increment: Self.kilograms(5), rounding: bar)
            #expect(isClose(next, toPounds: pounds + 5), "\(pounds) lb (\(stored) kg) → \(Self.pounds(next)) lb")
        }
    }

    @Test(arguments: feasiblePounds)
    func aTenPoundRaiseAddsTenPounds(pounds: Double) {
        for stored in storedLoads(pounds) {
            let next = PlateRounding.nextLoad(after: stored, increment: Self.kilograms(10), rounding: bar)
            #expect(isClose(next, toPounds: pounds + 10), "\(pounds) lb (\(stored) kg) → \(Self.pounds(next)) lb")
        }
    }

    /// A step smaller than the plate pair goes up to the next feasible load, not the one after.
    @Test(arguments: feasiblePounds)
    func aRaiseSmallerThanAPairReachesTheNextPair(pounds: Double) {
        for stored in storedLoads(pounds) {
            let next = PlateRounding.nextLoad(after: stored, increment: Self.kilograms(2.5), rounding: bar)
            #expect(isClose(next, toPounds: pounds + 5), "\(pounds) lb (\(stored) kg) → \(Self.pounds(next)) lb")
        }
    }

    /// A raise starts again from an exact load: the hundredth gap does not add up from one session to the next.
    @Test func successiveRaisesWalkTheWholeRange() {
        var load = PlateRounding.cents(Self.kilograms(45))
        for expected in Self.feasiblePounds.dropFirst() {
            load = PlateRounding.nextLoad(after: load, increment: Self.kilograms(5), rounding: bar)
            #expect(isClose(load, toPounds: expected))
        }
    }

    @Test(arguments: feasiblePounds)
    func aFeasibleLoadIsItsOwnFloorAndNearest(pounds: Double) {
        for stored in storedLoads(pounds) {
            let floor = PlateRounding.floorLoad(stored, increment: Self.kilograms(5), rounding: bar)
            let nearest = PlateRounding.nearestLoad(stored, increment: Self.kilograms(5), rounding: bar)
            #expect(floor == PlateRounding.cents(Self.kilograms(pounds)), "\(pounds) lb (\(stored) kg) → \(Self.pounds(floor)) lb")
            #expect(nearest == PlateRounding.cents(Self.kilograms(pounds)))
        }
    }

    /// Without a bar (machine, dumbbells): a 5 lb step, same loads stored to the hundredth.
    @Test(arguments: feasiblePounds)
    func anIncrementLoadIsItsOwnFloor(pounds: Double) {
        for stored in storedLoads(pounds) {
            let floor = PlateRounding.floorLoad(stored, increment: Self.kilograms(5), rounding: .increment)
            #expect(isCloseToTheCent(floor, toPounds: pounds), "\(pounds) lb (\(stored) kg) → \(Self.pounds(floor)) lb")
        }
    }

    /// The 50% warmup of a working load stored to the hundredth: 170 lb (77.11 kg) gives 85 lb, not 80.
    @Test(arguments: Array(stride(from: 50.0, through: 400, by: 10)))
    func halfOfAStoredLoadFloorsToTheFeasibleHalf(pounds: Double) {
        for stored in storedLoads(pounds) {
            let half = PlateRounding.floorLoad(stored * 0.5, increment: Self.kilograms(5), rounding: bar)
            let expected = max(45, (pounds / 2 / 5).rounded(.down) * 5)
            #expect(isCloseToTheCent(half, toPounds: expected), "\(pounds) lb (\(stored) kg) → \(Self.pounds(half)) lb")
        }
    }

    /// The scenario of issue #196: 150 lb stored as 68.04 kg, the top of the range reached, a 5 lb step. The proposal is
    /// 155 lb and reads « +5 lb », not 160 lb.
    @Test func theProgressionProposesFivePoundsMore() {
        let exercise = RoutineExercise(order: 0, exercise: .content(id: "exercise"), sets: 1, repsMin: 8, repsMax: 12,
                                       targetRPE: 8, restSeconds: 90)
        let last = WorkoutSet(order: 0, exercise: .content(id: "exercise"), exerciseName: "Exercice", setType: .working,
                              actualWeightKg: 68.04, actualReps: 12)
        PulseUnits.$scoped.withValue(Self.units) {
            let proposal = LoadProgression.propose(exercise: exercise, name: "Bench press", loadKind: .external,
                                                   tracksDuration: false, lastSets: [last], incrementKg: Self.kilograms(5),
                                                   rounding: bar, policy: .open, previousSets: [])
            #expect(proposal.sets.first?.isIncrease == true)
            #expect(proposal.sets.first?.weightKg.map { isClose($0, toPounds: 155) } == true)
            #expect(proposal.loadAdjustment?.reason.contains("+5 lb") == true)
        }
    }
}
