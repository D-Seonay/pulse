import Foundation
import PulseContent
import PulseDomain
import PulseServices
import Testing
@testable import TrainFeature

private let bench = ExerciseReference.content(id: "bench-press-barbell")

/// Three bench press sessions: Oct 2 60×10 (1RM 80), Oct 12 70×5 (78.75), Oct 26 72.5×5 (81.56), records recomputed.
@MainActor
private func benchFixture() async throws -> TrainFixture {
    let fixture = TrainFixture()
    try await fixture.log(on: TrainClock.date(month: 10, day: 2, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 10)])
    try await fixture.log(on: TrainClock.date(month: 10, day: 12, hour: 18), sets: [LoggedSet(weightKg: 70, reps: 5)])
    try await fixture.log(on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [LoggedSet(weightKg: 72.5, reps: 5)])
    _ = try await fixture.environment.records.recomputeAll()
    return fixture
}

@MainActor @Test func sheetShowsProgressionFromHistory() async throws {
    let fixture = try await benchFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.currentOneRepMax.map { ($0 * 10).rounded() / 10 } == 81.6)
    #expect(model.chart.count == 3)
    #expect(model.recentSessions.first?.setsText == "72,5 × 5")
    #expect(model.alternatives.map(\.reference) == [.content(id: "chest-press-machine"), .content(id: "bench-press-dumbbell"),
                                                    .content(id: "incline-chest-press-machine")])
}

@MainActor @Test func sheetShowsTheNoteOfTheLastSessionWithTheExercise() async throws {
    let fixture = try await benchFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.pinnedNote == nil)
    var last = try await fixture.log(on: TrainClock.date(month: 10, day: 28, hour: 18), sets: [LoggedSet(weightKg: 72.5, reps: 6)])
    last.exerciseNotes = [ExerciseNote(exercise: bench, text: "Banc cran 3")]
    try await fixture.environment.workouts.save(last)
    // A session in progress is not « la dernière fois ».
    var live = try await fixture.log(on: TrainClock.date(month: 10, day: 30, hour: 18), sets: [LoggedSet(weightKg: 75, reps: 5)],
                                     status: .inProgress)
    live.exerciseNotes = [ExerciseNote(exercise: bench, text: "Brouillon")]
    try await fixture.environment.workouts.save(live)
    await model.load()
    #expect(model.pinnedNote == "Banc cran 3")
}

@MainActor @Test func sheetComparesTheOneRepMaxWithThirtyDaysAgo() async throws {
    let fixture = try await benchFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    // Oct 2 is before Oct 3 (30 days before Nov 2): 81.5625 − 80.
    #expect(model.oneRepMaxChange30Days.map { ($0 * 100).rounded() / 100 } == 1.56)
    #expect(model.bestSet?.weightKg == 72.5)
    #expect(model.bestSet?.reps == 5)
    #expect(model.bestSet?.date == TrainClock.date(month: 10, day: 26, hour: 18))
    #expect(model.chart.map(\.date) == [TrainClock.date(month: 10, day: 2, hour: 18), TrainClock.date(month: 10, day: 12, hour: 18),
                                        TrainClock.date(month: 10, day: 26, hour: 18)])
    #expect(model.chart.map { ($0.value * 100).rounded() / 100 } == [80, 78.75, 81.56])
}

@MainActor @Test func sheetWithoutThirtyDayHistoryHasNoChange() async throws {
    let fixture = TrainFixture()
    try await fixture.log(on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [LoggedSet(weightKg: 72.5, reps: 5)])
    _ = try await fixture.environment.records.recomputeAll()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.currentOneRepMax != nil)
    #expect(model.oneRepMaxChange30Days == nil)
}

@MainActor @Test func sheetChartKeepsTheLastNinetyDaysOnly() async throws {
    let fixture = TrainFixture()
    try await fixture.log(on: TrainClock.date(month: 6, day: 1, hour: 18), sets: [LoggedSet(weightKg: 50, reps: 10)])
    try await fixture.log(on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [LoggedSet(weightKg: 72.5, reps: 5)])
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.chart.count == 1)
    #expect(model.recentSessions.count == 2)
}

@MainActor @Test func sheetSummarisesEachSessionWithoutWarmups() async throws {
    let fixture = TrainFixture()
    let session = try await fixture.log(on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [
        LoggedSet(weightKg: 40, reps: 10, type: .warmup),
        LoggedSet(weightKg: 60, reps: 8, rpe: 7),
        LoggedSet(weightKg: 70, reps: 5, rpe: 8.5),
        LoggedSet(weightKg: 70, reps: 5, rpe: 9)
    ])
    _ = try await fixture.environment.records.recomputeAll()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    let line = try #require(model.recentSessions.first)
    #expect(line.id == session.id)
    #expect(line.setsText == "60 × 8 · 70 × 5 · 5")
    #expect(line.maxRPE == 9)
    #expect(line.tonnageKg == 60 * 8 + 70 * 5 + 70 * 5)
    #expect(!line.hasRecord)
}

@MainActor @Test func sheetFlagsTheSessionsWhereARecordFell() async throws {
    let fixture = TrainFixture()
    try await fixture.log(on: TrainClock.date(month: 10, day: 12, hour: 18), sets: [LoggedSet(weightKg: 70, reps: 5)])
    try await fixture.log(on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [LoggedSet(weightKg: 72.5, reps: 5)])
    _ = try await fixture.environment.records.recomputeAll()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.recentSessions.map(\.hasRecord) == [true, false])
}

@MainActor @Test func sheetKeepsTheTenLatestSessions() async throws {
    let fixture = TrainFixture()
    for day in 1...12 {
        try await fixture.log(on: TrainClock.date(month: 10, day: day, hour: 18), sets: [LoggedSet(weightKg: 60, reps: 8)])
    }
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.recentSessions.count == 10)
    #expect(model.recentSessions.first?.date == TrainClock.date(month: 10, day: 12, hour: 18))
}

@MainActor @Test func sheetRemindsDeclaredPainAreas() async throws {
    let fixture = TrainFixture()
    try await fixture.saveProfile(painAreas: [.shoulders])
    let dips = ExerciseSheetModel(environment: fixture.environment, reference: .content(id: "dips"))
    await dips.load()
    #expect(dips.painReminder?.contains("épaules") == true)
    let curl = ExerciseSheetModel(environment: fixture.environment, reference: .content(id: "barbell-curl"))
    await curl.load()
    #expect(curl.painReminder == nil)

    let healthy = TrainFixture()
    try await healthy.saveProfile()
    let healthyDips = ExerciseSheetModel(environment: healthy.environment, reference: .content(id: "dips"))
    await healthyDips.load()
    #expect(healthyDips.painReminder == nil)
}

@MainActor @Test func settingTheIncrementStoresExerciseSettings() async throws {
    let fixture = TrainFixture()
    try await fixture.saveProfile()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.increment == 2.5)
    let existing = ExerciseSettings(exercise: bench, warmupSetCount: 3, createdAt: fixture.now, updatedAt: fixture.now)
    try await fixture.environment.exerciseSettings.save(existing)

    await model.setIncrement(1.25)
    #expect(model.increment == 1.25)
    let stored = try #require(try await fixture.environment.exerciseSettings.settings(for: bench))
    #expect(stored.incrementKg == 1.25)
    #expect(stored.warmupSetCount == 3)
    #expect(stored.id == existing.id)

    let reloaded = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await reloaded.load()
    #expect(reloaded.increment == 1.25)
}

@MainActor @Test func settingTheIncrementStaysOnTheQuarterKiloGrid() async throws {
    let fixture = TrainFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    await model.setIncrement(0)
    #expect(model.increment == 0.25)
    await model.setIncrement(42)
    #expect(model.increment == 20)
    await model.setIncrement(2.6)
    #expect(model.increment == 2.5)
}

@MainActor @Test func sheetForACustomExerciseShowsOnlyWhatExists() async throws {
    let fixture = TrainFixture()
    try await fixture.saveProfile(painAreas: [.shoulders, .knees])
    let custom = userExercise(name: "Zercher squat")
    try await fixture.store(custom)
    let model = ExerciseSheetModel(environment: fixture.environment, reference: .user(id: custom.id))
    await model.load()
    #expect(model.info?.name == "Zercher squat")
    #expect(model.info?.content == nil)
    #expect(model.painReminder == nil)
    #expect(model.alternatives.isEmpty)
    #expect(model.userExercise == custom)
    #expect(model.increment == 5)
}

@MainActor @Test func sheetForAnUnknownExerciseHasNoInfo() async {
    let model = ExerciseSheetModel(environment: TrainFixture().environment, reference: .content(id: "does-not-exist"))
    await model.load()
    #expect(model.info == nil)
    #expect(model.chart.isEmpty)
}

@MainActor @Test func sheetColoursPrimaryMusclesBrighterThanSecondaryOnes() async {
    let model = ExerciseSheetModel(environment: TrainFixture().environment, reference: bench)
    await model.load()
    #expect(model.muscleLevels[.chest] == 4)
    #expect(model.muscleLevels[.triceps] == 2)
}

@MainActor @Test func sheetSummarisesTheChartForVoiceOver() async throws {
    let fixture = try await benchFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    let summary = try #require(model.chartSummary)
    #expect(summary.contains("3 séances"))
    #expect(summary.contains("2 octobre"))
    #expect(summary.contains("26 octobre"))
    #expect(summary.contains("80"))
    #expect(summary.contains("81,6"))
    #expect(summary.hasPrefix("Maximum estimé sur une répétition, 3 séances : "))
    #expect(summary.contains(" kilos le 2 octobre") && !summary.contains("kg") && !summary.contains("1RM"))
    let empty = ExerciseSheetModel(environment: TrainFixture().environment, reference: bench)
    await empty.load()
    #expect(empty.chartSummary == nil)
}

/// Assisted pull-ups: the best set is the least assisted, the assistance does not count in the tonnage and is shown
/// as negative.
@MainActor @Test func assistedSetsRankByTheLeastAssistance() async throws {
    let fixture = TrainFixture()
    let assisted = ExerciseReference.content(id: "assisted-pull-up-machine")
    try await fixture.log(assisted, on: TrainClock.date(month: 10, day: 12, hour: 18), sets: [
        LoggedSet(weightKg: 25, reps: 10), LoggedSet(weightKg: 15, reps: 6), LoggedSet(weightKg: 15, reps: 8)
    ])
    try await fixture.log(assisted, on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [
        LoggedSet(weightKg: 40, reps: 12), LoggedSet(weightKg: 25, reps: 8)
    ])
    let model = ExerciseSheetModel(environment: fixture.environment, reference: assisted)
    await model.load()
    let best = try #require(model.bestSet)
    #expect(best == BestSet(weightKg: 15, reps: 8, date: TrainClock.date(month: 10, day: 12, hour: 18), isAssisted: true))
    #expect(best.text == "−15 × 8")
    #expect(model.recentSessions.map(\.setsText) == ["−40 × 12 · −25 × 8", "−25 × 10 · −15 × 6 · 8"])
    #expect(model.recentSessions.map(\.tonnageKg) == [0, 0])
}

@MainActor @Test func bestSetTextReadsTheLoad() {
    let date = TrainClock.date(month: 10, day: 26, hour: 18)
    #expect(BestSet(weightKg: 72.5, reps: 5, date: date).text == "72,5 × 5")
    #expect(BestSet(weightKg: 0, reps: 12, date: date).text == "12 répétitions")
    #expect(BestSet(weightKg: 0, reps: 12, date: date, isAssisted: true).text == "12 répétitions")
}

@MainActor @Test func sheetBuildsAnAudioGraphDescriptorFromTheChart() async throws {
    let fixture = try await benchFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    let built = try #require(model.chartDescriptor).makeChartDescriptor()
    #expect(built.title == "Maximum estimé sur une répétition")
    #expect(built.summary == model.chartSummary)
    #expect(built.series.count == 1 && built.series[0].dataPoints.count == model.chart.count)
    let values = model.chart.map(\.value)
    #expect(built.yAxis?.range == (values.min() ?? 0)...(values.max() ?? 0))
    let provider = try #require(built.yAxis?.valueDescriptionProvider)
    #expect(provider(1) == "1 kilo" && provider(80) == "80 kilos")
    let empty = ExerciseSheetModel(environment: TrainFixture().environment, reference: bench)
    await empty.load()
    #expect(empty.chartDescriptor == nil)
}

@MainActor @Test func sheetSaysItsIndicatorsInWords() async throws {
    let fixture = try await benchFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.oneRepMaxSpokenText.hasSuffix(" kilos") && !model.oneRepMaxSpokenText.contains("kg"))
    #expect(model.bestSetSpokenText.hasSuffix("répétitions") || model.bestSetSpokenText.hasSuffix("répétition"))
    #expect(model.bestSetSpokenText.contains(" kilos, "))
    let change = try #require(model.oneRepMaxChangeSpokenText)
    #expect(change.hasSuffix(" en 30 jours") && (change.hasPrefix("en hausse de") || change.hasPrefix("en baisse de")
        || change == "inchangé en 30 jours"))
    let empty = ExerciseSheetModel(environment: TrainFixture().environment, reference: bench)
    await empty.load()
    #expect(empty.oneRepMaxSpokenText == "aucune valeur" && empty.bestSetSpokenText == "aucune série")
    #expect(empty.oneRepMaxChangeSpokenText == nil)
}

@MainActor @Test func historyLinesCarrySpokenSets() async throws {
    let fixture = TrainFixture()
    let date = TrainClock.date(month: 10, day: 26, hour: 18)
    try await fixture.log(on: date, sets: [LoggedSet(weightKg: 70, reps: 5), LoggedSet(weightKg: 70, reps: 5)])
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    #expect(model.recentSessions.first?.setsText == "70 × 5 · 5")
    #expect(model.recentSessions.first?.spokenSetsText == "70 kilos, 2 séries de 5 répétitions")
}

@MainActor @Test func sheetSpeaksEachChartPointWithItsDateAndValue() async throws {
    let fixture = try await benchFixture()
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    let first = try #require(model.chart.first)
    let spoken = model.pointSpoken(first)
    #expect(spoken.label == "2 octobre")
    #expect(spoken.value.hasSuffix(" kilos") && !spoken.value.contains("kg"))
    #expect(model.pointSpoken(ChartPoint(date: first.date, value: 1)).value == "1 kilo")
}

@MainActor @Test func sheetFlagsAPlateauWithAVariant() async throws {
    // 80 × 5 (90 kg estimated) on October 1, then four sessions with no improvement until October 29: 4 weeks.
    let fixture = TrainFixture()
    for (day, reps) in [(1, 5), (8, 4), (15, 5), (22, 4), (29, 5)] {
        try await fixture.log(on: TrainClock.date(month: 10, day: day, hour: 18), sets: [LoggedSet(weightKg: 80, reps: reps)])
    }
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    let plateau = try #require(model.plateau)
    #expect(plateau.bestDate == TrainClock.date(month: 10, day: 1, hour: 18) && plateau.sessionCount == 4)
    #expect(model.plateauVariant != nil && model.plateauVariant?.reference != bench)

    // A progression three weeks from the best: no plateau.
    let progressing = try await benchFixture()
    let other = ExerciseSheetModel(environment: progressing.environment, reference: bench)
    await other.load()
    #expect(other.plateau == nil && other.plateauVariant == nil)
}

/// RPE off on the detail screen (Overload, `SPEC.md` §7.8): « Dernières séances » no longer shows the exercise's RPE, neither on screen
/// nor to VoiceOver, without erasing it; turning it back on makes it reappear.
@MainActor @Test func sheetHidesTheRPEOfTheRecentSessionsWhenItIsTurnedOff() async throws {
    let fixture = TrainFixture()
    try await fixture.log(on: TrainClock.date(month: 10, day: 26, hour: 18), sets: [LoggedSet(weightKg: 70, reps: 5, rpe: 8.5)])
    let date = TrainClock.date(month: 10, day: 27, hour: 8)
    try await fixture.environment.exerciseSettings.save(ExerciseSettings(exercise: bench, rpeEnabled: false, createdAt: date,
                                                                         updatedAt: date))
    let model = ExerciseSheetModel(environment: fixture.environment, reference: bench)
    await model.load()
    let line = try #require(model.recentSessions.first)
    #expect(line.maxRPE == nil)
    #expect(!TrainText.spokenHistoryLine(line, dateText: "26 octobre").contains("RPE"))

    await model.setRPEEnabled(true)
    #expect(model.recentSessions.first?.maxRPE == 8.5)
    await model.setRPEEnabled(false)
    #expect(model.recentSessions.first?.maxRPE == nil)
}

/// A repository that remembers whether a read brought back all the sessions, sets included.
private actor WholeHistoryWatcher: WorkoutRepository {
    let inner: any WorkoutRepository
    private(set) var readEverything = false
    private(set) var exerciseReads: [Set<ExerciseReference>] = []

    init(inner: any WorkoutRepository) { self.inner = inner }

    func sessions(from: Date, to: Date) async throws -> [WorkoutSession] {
        readEverything = true
        return try await inner.sessions(from: from, to: to)
    }

    func sessionHeaders(from: Date, to: Date) async throws -> [WorkoutSession] {
        try await inner.sessionHeaders(from: from, to: to)
    }

    func sessions(containing exercises: Set<ExerciseReference>, from: Date, to: Date) async throws -> [WorkoutSession] {
        exerciseReads.append(exercises)
        return try await inner.sessions(containing: exercises, from: from, to: to)
    }

    func session(id: UUID) async throws -> WorkoutSession? { try await inner.session(id: id) }
    func save(_ session: WorkoutSession) async throws { try await inner.save(session) }
    func delete(id: UUID) async throws { try await inner.delete(id: id) }

    func lastSets(for exercise: ExerciseReference, startedBefore date: Date) async throws -> [WorkoutSet] {
        try await inner.lastSets(for: exercise, startedBefore: date)
    }

    func recentSessions(for exercise: ExerciseReference, startedBefore date: Date, limit: Int) async throws
        -> [RecentExerciseSession] {
        try await inner.recentSessions(for: exercise, startedBefore: date, limit: limit)
    }

    func completedPulseSessionCount(kind: SessionKind) async throws -> Int {
        try await inner.completedPulseSessionCount(kind: kind)
    }

    func oldestRecordedStart(before date: Date, excluding excluded: UUID?) async throws -> Date? {
        try await inner.oldestRecordedStart(before: date, excluding: excluded)
    }
}

/// The detail screen reads only the sessions of its exercise (#291): opened more often from the muscle page and the variants, it
/// no longer reads the whole history. The content stays that of the full read.
@MainActor @Test func sheetReadsOnlyTheSessionsOfItsExercise() async throws {
    let fixture = try await benchFixture()
    try await fixture.log(.content(id: "back-squat-barbell"), on: TrainClock.date(month: 10, day: 20, hour: 18),
                          sets: [LoggedSet(weightKg: 100, reps: 5)])
    var environment = fixture.environment
    let watcher = WholeHistoryWatcher(inner: environment.workouts)
    environment.workouts = watcher
    let model = ExerciseSheetModel(environment: environment, reference: bench)
    await model.load()
    #expect(await !watcher.readEverything)
    #expect(await watcher.exerciseReads == [[bench]])
    #expect(model.chart.count == 3)
    #expect(model.recentSessions.count == 3)
}
