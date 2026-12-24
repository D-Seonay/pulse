import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing

/// The dose by weight (#182) on the service side: the latest known weight sets the dose of the screen, reminders, each intake and
/// Apple Health; with no weight, the last recorded dose stays.
struct SupplementDosePerKgServiceTests {
    private typealias Fixture = SupplementFixtures
    private let repository = InMemorySupplementRepository()
    private let profiles = InMemoryProfileRepository()
    private let measurements = InMemoryBodyMeasurementRepository()
    private let reminders = StubSupplementReminderScheduler()
    private let health = StubSupplementHealthWriter()
    private let clock = MutableClock("2026-11-20T07:00")
    private let service: SupplementService

    init() {
        let clock = clock
        service = SupplementService(supplements: repository, programs: InMemoryProgramRepository(), profiles: profiles,
                                    workouts: InMemoryWorkoutRepository(), reminders: reminders, health: health,
                                    measurements: measurements, calendar: TestClock.calendar, now: { clock.now })
    }

    private func weigh(_ kilograms: Double, at text: String) async throws {
        let date = TestClock.date(text)
        try await measurements.save(BodyMeasurement(date: date, weightKg: kilograms, source: .manual, createdAt: date,
                                                    updatedAt: date))
    }

    private func creatine(ratio: Double = 0.1, dose: Double = 7, health: SupplementHealthType? = nil,
                          unit: DoseUnit = .gram) -> Supplement {
        var supplement = Fixture.supplement("Créatine", unit: unit, dose: dose, health: health)
        supplement.doseMode = .perKg(ratio: ratio)
        return supplement
    }

    private func intakes() async throws -> [SupplementIntake] {
        try await repository.intakes(from: .distantPast, to: .distantFuture).sorted { $0.takenAt < $1.takenAt }
    }

    @Test func theOverviewShowsTheLatestWeightAndTheComputedDose() async throws {
        try await weigh(75, at: "2026-11-19T07:30")
        try await service.save(creatine())

        let overview = try await service.overview()
        #expect(overview.weightKg == 75)
        #expect(overview.items.first?.supplement.dose == 7.5)
        #expect(overview.supplements.first?.dose == 7.5)
        #expect(overview.supplements.first?.doseMode == .perKg(ratio: 0.1))
    }

    @Test func remindersSayTheComputedDose() async throws {
        try await weigh(75, at: "2026-11-19T07:30")
        try await service.save(creatine())
        let body = try #require(await reminders.reminders.first?.body)
        #expect(body.hasPrefix(SupplementText.dose(7.5, unit: .gram)))
    }

    /// The intake keeps the dose of its day: the history does not move when the weight changes. The weight is the one of Pulse's other
    /// calculations, the trend (average of the weigh-ins of the last 7 days): 75 then 85 kg make 80 kg.
    @Test func eachIntakeKeepsTheDoseComputedWhenItWasTaken() async throws {
        try await weigh(75, at: "2026-11-19T07:30")
        let supplement = creatine()
        try await service.save(supplement)
        #expect(try await service.take(supplementID: supplement.id))

        try await weigh(85, at: "2026-11-21T07:30")
        clock.set("2026-11-21T09:00")
        #expect(try await service.take(supplementID: supplement.id))

        #expect(try await intakes().map(\.dose) == [7.5, 8])
    }

    @Test func healthReceivesTheComputedDose() async throws {
        try await weigh(75, at: "2026-11-19T07:30")
        let caffeine = creatine(ratio: 3, dose: 200, health: .caffeine, unit: .mg)
        try await service.save(caffeine)
        try await service.take(supplementID: caffeine.id)

        let intake = try #require(try await intakes().first)
        #expect(intake.dose == 230 && intake.writtenToHealthKit)
        #expect(await health.saved.values.map(\.amount) == [230])
        #expect(await health.saved.values.map(\.intakeID) == [intake.id])
    }

    /// A Health write retried later writes the dose of the intake, not the one of the new weight.
    @Test func aRetriedHealthWriteKeepsTheDoseOfTheIntake() async throws {
        try await weigh(75, at: "2026-11-19T07:30")
        await health.setFailsOnSave(true)
        let caffeine = creatine(ratio: 3, dose: 200, health: .caffeine, unit: .mg)
        try await service.save(caffeine)
        try await service.take(supplementID: caffeine.id)
        #expect(await health.saved.isEmpty)

        clock.set("2026-11-20T08:00")
        try await weigh(105, at: "2026-11-20T07:30")   // tendance 90 kg : 270 mg si la dose était recalculée
        await health.setFailsOnSave(false)
        await service.retryHealthWrites()
        #expect(await health.saved.values.map(\.amount) == [230])
    }

    @Test func withoutAnyWeightTheLastSavedDoseIsUsed() async throws {
        let supplement = creatine(dose: 7)
        try await service.save(supplement)

        let overview = try await service.overview()
        #expect(overview.weightKg == nil)
        #expect(overview.supplements.first?.dose == 7)
        try await service.take(supplementID: supplement.id)
        #expect(try await intakes().first?.dose == 7)
    }

    @Test func theProfileWeightIsUsedWithoutMeasurements() async throws {
        try await profiles.save(UserProfile(weightKg: 70))
        try await service.save(creatine())
        let overview = try await service.overview()
        #expect(overview.weightKg == 70)
        #expect(overview.supplements.first?.dose == 7)
    }

    @Test func aFixedDoseIgnoresTheWeight() async throws {
        try await weigh(75, at: "2026-11-19T07:30")
        let fixed = Fixture.supplement("Créatine", dose: 5)
        try await service.save(fixed)
        try await service.take(supplementID: fixed.id)
        #expect(try await service.overview().supplements.first?.dose == 5)
        #expect(try await intakes().first?.dose == 5)
    }
}

/// The calculation preview in the form, in kilos and pounds, and the written ratio.
struct SupplementDosePerKgTextTests {
    @Test func previewInKilograms() {
        let units = PulseUnits(weightUnit: .kg)
        #expect(SupplementText.perKgPreview(ratio: 0.1, unit: .gram, weightKg: 75, units: units) == "75 kg × 0,1 g/kg = 7,5 g")
        #expect(SupplementText.perKgPreview(ratio: 3, unit: .mg, weightKg: 74.84, units: units) == "74,8 kg × 3 mg/kg = 220 mg")
    }

    /// The ratio stays per kilo: in pounds, the weight is also given in kilos, the one used for the calculation.
    @Test func previewInPoundsShowsTheKilograms() {
        let units = PulseUnits(weightUnit: .lb)
        #expect(SupplementText.perKgPreview(ratio: 0.1, unit: .gram, weightKg: 74.84, units: units)
            == "165 lb (74,8 kg) × 0,1 g/kg = 7,5 g")
    }

    @Test func noPreviewWithoutWeightRatioOrForServings() {
        let units = PulseUnits(weightUnit: .kg)
        #expect(SupplementText.perKgPreview(ratio: 0.1, unit: .gram, weightKg: nil, units: units) == nil)
        #expect(SupplementText.perKgPreview(ratio: 0, unit: .gram, weightKg: 75, units: units) == nil)
        #expect(SupplementText.perKgPreview(ratio: 0.1, unit: .serving, weightKg: 75, units: units) == nil)
    }

    @Test func ratioText() {
        #expect(SupplementText.ratio(0.1, unit: .gram) == "0,1 g/kg")
        #expect(SupplementText.ratio(0.033, unit: .mg) == "0,033 mg/kg")
        #expect(SupplementText.ratio(40, unit: .iu) == "40 UI/kg")
        #expect(SupplementText.ratio(0.5, unit: .microgram) == "0,5 µg/kg")
        #expect(SupplementText.ratio(0.2, unit: .ml) == "0,2 ml/kg")
    }

    /// A small ratio keeps its significant digits: never « 0 g/kg ».
    @Test func aSmallRatioKeepsItsSignificantDigits() {
        #expect(SupplementText.ratio(0.0005, unit: .gram) == "0,0005 g/kg")
        #expect(SupplementText.ratioNumber(0.000_012_3) == "0,0000123")
        #expect(SupplementText.ratioNumber(1.2345) == "1,23")
        #expect(SupplementText.ratioNumber(0.0333) == "0,0333")
        #expect(SupplementText.ratioNumber(40) == "40")
        #expect(SupplementText.ratioNumber(2_500) == "2500")
    }

    /// A dose too small to display has no preview: the form suggests a smaller unit.
    @Test func noPreviewForADoseTooSmallToDisplay() {
        #expect(SupplementText.perKgPreview(ratio: 0.002, unit: .gram, weightKg: 70, units: PulseUnits(weightUnit: .kg)) == nil)
    }

    @Test func ratioAndPreviewInEnglish() {
        AppLanguage.inEnglish {
            #expect(SupplementText.ratio(40, unit: .iu) == "40 IU/kg")
            #expect(SupplementText.perKgPreview(ratio: 0.1, unit: .gram, weightKg: 74.84, units: PulseUnits(weightUnit: .lb))
                == "165 lb (74.8 kg) × 0.1 g/kg = 7.5 g")
        }
    }
}

/// The weight for doses is read over a bounded window (30 days), the full history only as a fallback, and only once per
/// check.
struct SupplementDosePerKgWeightReadTests {
    private let repository = InMemorySupplementRepository()
    private let measurements = RecordingBodyMeasurementRepository()
    private let reminders = StubSupplementReminderScheduler()
    private let clock = MutableClock("2026-11-20T07:00")
    private let service: SupplementService

    init() {
        let clock = clock
        service = SupplementService(supplements: repository, programs: InMemoryProgramRepository(),
                                    profiles: InMemoryProfileRepository(), workouts: InMemoryWorkoutRepository(),
                                    reminders: reminders, health: nil, measurements: measurements, calendar: TestClock.calendar,
                                    now: { clock.now })
    }

    private func creatine() -> Supplement {
        var supplement = SupplementFixtures.supplement("Créatine", dose: 7)
        supplement.doseMode = .perKg(ratio: 0.1)
        return supplement
    }

    @Test func aTakeReadsTheWeighInsOnceOnABoundedWindow() async throws {
        try await measurements.add(75, at: "2026-11-19T07:30")
        let supplement = creatine()
        try await service.save(supplement)
        await measurements.resetReads()

        #expect(try await service.take(supplementID: supplement.id))
        let reads = await measurements.reads
        #expect(reads.count == 1)
        #expect(!reads.contains(.distantPast))
        #expect(try await repository.intakes(from: .distantPast, to: .distantFuture).first?.dose == 7.5)
    }

    @Test func theOverviewReadsOnlyTheRecentWindowWithARecentWeighIn() async throws {
        try await measurements.add(75, at: "2026-11-19T07:30")
        try await service.save(creatine())
        await measurements.resetReads()
        #expect(try await service.overview().weightKg == 75)
        #expect(await !measurements.reads.contains(.distantPast))
    }

    /// With no recent weigh-in, the latest weigh-in, even an old one, stays the weight: the full history is read as a fallback.
    @Test func anOldWeighInIsStillFoundInTheFullHistory() async throws {
        try await measurements.add(80, at: "2026-08-01T07:30")
        try await service.save(creatine())
        await measurements.resetReads()
        #expect(try await service.overview().weightKg == 80)
        #expect(await measurements.reads.contains(.distantPast))
    }
}

/// In-memory weigh-ins that note the start of each read.
actor RecordingBodyMeasurementRepository: BodyMeasurementRepository {
    private let base = InMemoryBodyMeasurementRepository()
    private(set) var reads: [Date] = []

    func add(_ kilograms: Double, at text: String) async throws {
        let date = TestClock.date(text)
        try await base.save(BodyMeasurement(date: date, weightKg: kilograms, source: .manual, createdAt: date, updatedAt: date))
    }

    func resetReads() {
        reads = []
    }

    func measurements(from: Date, to: Date) async throws -> [BodyMeasurement] {
        reads.append(from)
        return try await base.measurements(from: from, to: to)
    }

    func save(_ measurement: BodyMeasurement) async throws {
        try await base.save(measurement)
    }

    func delete(id: UUID) async throws {
        try await base.delete(id: id)
    }
}
