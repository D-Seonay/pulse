import PulseDomain
@testable import PulseRecoveryEngine
import Testing

/// Barre de 45 lb, disques de 2,5 lb : les charges faisables vont de 5 lb en 5 lb. Tout est stocké en kilos, et une charge
/// passée par `nearestLoad` ou `floorLoad` est arrondie au centième (150 lb : 68,04 kg pour 68,0389), d'où l'issue #196.
struct PlateRoundingPoundsTests {
    private static let units = PulseUnits(weightUnit: .lb, measurementSystem: .us)
    private static let feasiblePounds = Array(stride(from: 45.0, through: 400, by: 5))

    private static func kilograms(_ pounds: Double) -> Double { units.kilograms(displayed: pounds) }
    private static func pounds(_ kilograms: Double) -> Double { units.displayedWeight(kilograms: kilograms) }

    private let bar = WeightRounding.plates(barKg: kilograms(45), smallestPlateKg: kilograms(2.5))

    /// Les charges faisables telles qu'elles peuvent être stockées : exactes (saisie au clavier) ou au centième de kilo.
    private func storedLoads(_ pounds: Double) -> [Double] {
        let exact = Self.kilograms(pounds)
        return [exact, PlateRounding.cents(exact)]
    }

    private func isClose(_ kilograms: Double, toPounds expected: Double) -> Bool {
        abs(Self.pounds(kilograms) - expected) < 0.001
    }

    /// Pour une charge rendue au centième de kilo : un demi-centième vaut 0,011 lb.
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

    /// Un pas plus petit que la paire de disques monte à la charge faisable suivante, pas à celle d'après.
    @Test(arguments: feasiblePounds)
    func aRaiseSmallerThanAPairReachesTheNextPair(pounds: Double) {
        for stored in storedLoads(pounds) {
            let next = PlateRounding.nextLoad(after: stored, increment: Self.kilograms(2.5), rounding: bar)
            #expect(isClose(next, toPounds: pounds + 5), "\(pounds) lb (\(stored) kg) → \(Self.pounds(next)) lb")
        }
    }

    /// Une hausse repart d'une charge exacte : l'écart du centième ne se cumule pas d'une séance à l'autre.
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

    /// Sans barre (machine, haltères) : un pas de 5 lb, mêmes charges stockées au centième.
    @Test(arguments: feasiblePounds)
    func anIncrementLoadIsItsOwnFloor(pounds: Double) {
        for stored in storedLoads(pounds) {
            let floor = PlateRounding.floorLoad(stored, increment: Self.kilograms(5), rounding: .increment)
            #expect(isCloseToTheCent(floor, toPounds: pounds), "\(pounds) lb (\(stored) kg) → \(Self.pounds(floor)) lb")
        }
    }

    /// L'échauffement à 50 % d'une charge de travail stockée au centième : 170 lb (77,11 kg) donnent 85 lb, pas 80.
    @Test(arguments: Array(stride(from: 50.0, through: 400, by: 10)))
    func halfOfAStoredLoadFloorsToTheFeasibleHalf(pounds: Double) {
        for stored in storedLoads(pounds) {
            let half = PlateRounding.floorLoad(stored * 0.5, increment: Self.kilograms(5), rounding: bar)
            let expected = max(45, (pounds / 2 / 5).rounded(.down) * 5)
            #expect(isCloseToTheCent(half, toPounds: expected), "\(pounds) lb (\(stored) kg) → \(Self.pounds(half)) lb")
        }
    }

    @Test func kilogramLoadsKeepTheirRounding() {
        let kilos = WeightRounding.plates(barKg: 20, smallestPlateKg: 1.25)
        #expect(PlateRounding.nextLoad(after: 60, increment: 2.5, rounding: kilos) == 62.5)
        #expect(PlateRounding.nextLoad(after: 60, increment: 2.51, rounding: kilos) == 65)
        #expect(PlateRounding.floorLoad(62.49, increment: 2.5, rounding: kilos) == 60)
        #expect(PlateRounding.floorLoad(29.99, increment: 2.5, rounding: .increment) == 27.5)
    }

    /// Le scénario de l'issue #196 : 150 lb stockées 68,04 kg, le haut de la fourchette atteint, un pas de 5 lb. La proposition
    /// est 155 lb et se lit « +5 lb », pas 160 lb.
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
