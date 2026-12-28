import Foundation
@testable import PulsePersistence
import SwiftData
import Testing

private let drift = "Un modèle partagé a changé : figer sa copie dans la version précédente du schéma avant de le modifier."

@Test func v1SchemaMatchesItsFrozenFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV1.self), against: "schema-v1")
}

@Test func v2SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV2.self), against: "schema-v2")
}

@Test func v2OnlyAddsTheTwoM3Fields() {
    let v1 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV1.self)))
    let v2 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV2.self)))
    #expect(v1.subtracting(v2).isEmpty)
    #expect(v2.subtracting(v1).compactMap { $0.split(separator: ":").first.map(String.init) }.sorted()
        == ["StoredDailyRecovery.originalSessionChosen", "StoredProfile.firstName"])
}

@Test func v3SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV3.self), against: "schema-v3")
}

@Test func v3OnlyAddsTheM4Fields() {
    let v2 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV2.self)))
    let v3 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV3.self)))
    #expect(v2.subtracting(v3).isEmpty)
    let added = v3.subtracting(v2).compactMap { $0.split(separator: ":").first.map(String.init) }.filter { !$0.contains(" -> ") }
    #expect(Set(added) == [
        "StoredExerciseSettings.contentExerciseID", "StoredExerciseSettings.createdAt", "StoredExerciseSettings.deletedAt",
        "StoredExerciseSettings.id", "StoredExerciseSettings.incrementKg", "StoredExerciseSettings.updatedAt",
        "StoredExerciseSettings.userExerciseID", "StoredExerciseSettings.warmupSetCount",
        "StoredRoutineDay.createdAt", "StoredRoutineDay.updatedAt",
        "StoredRoutineExercise.createdAt", "StoredRoutineExercise.setTargets", "StoredRoutineExercise.updatedAt",
        "StoredUserExercise.isCompound", "StoredUserExercise.loadKind", "StoredUserExercise.tracksDuration",
        "StoredWorkoutSession.exerciseNotes",
        "StoredWorkoutSet.createdAt", "StoredWorkoutSet.durationSeconds", "StoredWorkoutSet.updatedAt"
    ])
}

@Test func v4SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV4.self), against: "schema-v4")
}

@Test func v4OnlyAddsTheThreeLocalModels() {
    let v3 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV3.self)))
    let v4 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV4.self)))
    #expect(v3.subtracting(v4).isEmpty)
    let added = v4.subtracting(v3).compactMap { $0.split(separator: ".").first.map(String.init) }
    #expect(Set(added) == ["StoredImportedBodyMeasurement", "StoredImportedWorkout", "StoredRecoveryReading"])
}

@Test func v5SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV5.self), against: "schema-v5")
}

@Test func v5OnlyAddsTheThreeRunModels() {
    let v4 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV4.self)))
    let v5 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV5.self)))
    #expect(v4.subtracting(v5).isEmpty)
    let added = v5.subtracting(v4)
    #expect(Set(added.compactMap { $0.split(separator: ".").first.map(String.init) })
        == ["StoredRunDraft", "StoredRunHealthSummary", "StoredRunTrack"])
    #expect(added.contains { $0.hasPrefix("StoredRunTrack.points:") && $0.contains("externalStorage") })
    #expect(!added.contains { $0.hasPrefix("StoredRunTrack.") && $0.contains("unique") })
}

@Test func v6SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV6.self), against: "schema-v6")
}

@Test func v6OnlyAddsSessionPhotos() {
    let v5 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV5.self)))
    let v6 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV6.self)))
    #expect(v5.subtracting(v6).isEmpty)
    let added = v6.subtracting(v5)
    #expect(Set(added.compactMap { $0.split(separator: ".").first.map(String.init) }) == ["StoredSessionPhoto"])
    #expect(added.contains { $0.hasPrefix("StoredSessionPhoto.imageData:") && $0.contains("externalStorage") })
    #expect(added.contains { $0.hasPrefix("StoredSessionPhoto.thumbnailData:") && $0.contains("externalStorage") })
    #expect(!added.contains { $0.hasPrefix("StoredSessionPhoto.") && $0.contains("unique") })
}

@Test func v7SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV7.self), against: "schema-v7")
}

@Test func v7OnlyAddsTheFourSleepStageFields() {
    let v6 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV6.self)))
    let v7 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV7.self)))
    #expect(v6.subtracting(v7).isEmpty)
    let added = v7.subtracting(v6)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredRecoveryReading.awakeMinutes", "StoredRecoveryReading.coreMinutes",
            "StoredRecoveryReading.remMinutes", "StoredRecoveryReading.unspecifiedMinutes"])
}

@Test func v8SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV8.self), against: "schema-v8")
}

@Test func v8OnlyAddsTheFiveSleepSettings() {
    let v7 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV7.self)))
    let v8 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV8.self)))
    #expect(v7.subtracting(v8).isEmpty)
    let added = v8.subtracting(v7)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredProfile.bedtimeReminderEnabled", "StoredProfile.bedtimeReminderLeadMinutes",
            "StoredProfile.sleepGoalMinutes", "StoredProfile.weekdayWakeMinutes", "StoredProfile.weekendWakeMinutes"])
}

@Test func v9SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV9.self), against: "schema-v9")
}

/// V9 only adds optional fields or fields with a default value, and a local model: no uniqueness constraint on the
/// synced side (CloudKit refuses them).
@Test func v9OnlyAddsDayKeysAndDraftChunks() {
    let v8 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV8.self)))
    let v9 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV9.self)))
    #expect(v8.subtracting(v9).isEmpty)
    let added = v9.subtracting(v8)
    let fields = Set(added.compactMap { $0.split(separator: ":").first.map(String.init) }.filter { !$0.hasPrefix("StoredRunDraftChunk.") })
    #expect(fields == ["StoredCheckIn.dayKey", "StoredDailyRecovery.dayKey", "StoredRecoveryReading.dayKey",
                       "StoredRunDraft.chunkCount", "StoredRunDraft.isChunked", "StoredRunDraft.lastPointAt",
                       "StoredRunDraft.storedHeartRateCount", "StoredRunDraft.storedPointCount"])
    #expect(added.contains { $0.hasPrefix("StoredRunDraftChunk.points:") })
    #expect(!added.contains { ($0.hasPrefix("StoredCheckIn.") || $0.hasPrefix("StoredDailyRecovery.")) && $0.contains("unique") })
}

@Test func v10SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV10.self), against: "schema-v10")
}

/// V10 only adds the journal, synced: no required field without a default value, no uniqueness constraint.
@Test func v10OnlyAddsJournalEntries() {
    let v9 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV9.self)))
    let v10 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV10.self)))
    #expect(v9.subtracting(v10).isEmpty)
    let added = v10.subtracting(v9)
    #expect(Set(added.compactMap { $0.split(separator: ".").first.map(String.init) }) == ["StoredJournalEntry"])
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredJournalEntry.createdAt", "StoredJournalEntry.day", "StoredJournalEntry.dayKey", "StoredJournalEntry.deletedAt",
            "StoredJournalEntry.id", "StoredJournalEntry.note", "StoredJournalEntry.tags", "StoredJournalEntry.updatedAt"])
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v11SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV11.self), against: "schema-v11")
}

/// V11 only adds fields to the profile and to the per-exercise settings, synced: optional or with a default value,
/// with no uniqueness constraint (CloudKit refuses them).
@Test func v11OnlyAddsBarsTrainingAgeAndExerciseSettings() {
    let v10 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV10.self)))
    let v11 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV11.self)))
    #expect(v10.subtracting(v11).isEmpty)
    let added = v11.subtracting(v10)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredExerciseSettings.barType", "StoredExerciseSettings.goalReps", "StoredExerciseSettings.goalSetAt",
            "StoredExerciseSettings.goalWeightKg", "StoredExerciseSettings.progressionEnabled", "StoredExerciseSettings.rpeEnabled",
            "StoredProfile.ezBarWeightKg", "StoredProfile.trainingAge", "StoredProfile.trainingAgeSetAt",
            "StoredProfile.trapBarWeightKg", "StoredProfile.womenBarWeightKg"])
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v12SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV12.self), against: "schema-v12")
}

/// V12 only adds the guided intervals of the run day and the efforts of the track, synced: optional, with no
/// uniqueness constraint (CloudKit refuses them).
@Test func v12OnlyAddsGuidedIntervals() {
    let v11 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV11.self)))
    let v12 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV12.self)))
    #expect(v11.subtracting(v12).isEmpty)
    let added = v12.subtracting(v11)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredRoutineDay.runIntervals", "StoredRunTrack.intervalEfforts"])
    #expect(added.allSatisfy { $0.contains("Optional<Data>") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v13SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV13.self), against: "schema-v13")
}

/// V13 only adds the profile appearance, synced: text with a default value, with no uniqueness constraint
/// (CloudKit refuses them).
@Test func v13OnlyAddsTheAppearance() {
    let v12 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV12.self)))
    let v13 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV13.self)))
    #expect(v12.subtracting(v13).isEmpty)
    let added = v13.subtracting(v12)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) }) == ["StoredProfile.appearance"])
    #expect(added.allSatisfy { $0.contains("String") && !$0.contains("Optional") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v14SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV14.self), against: "schema-v14")
}

/// V14 only adds the per-kilo ratio of the supplements (#182), synced: optional, with no uniqueness constraint (CloudKit
/// refuses them). An earlier supplement reads back as a fixed dose.
@Test func v14OnlyAddsTheDosePerKg() {
    let v13 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV13.self)))
    let v14 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV14.self)))
    #expect(v13.subtracting(v14).isEmpty)
    let added = v14.subtracting(v13)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) }) == ["StoredSupplement.dosePerKg"])
    #expect(added.allSatisfy { $0.contains("Optional<Double>") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v15SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV15.self), against: "schema-v15")
}

/// V15 only adds the two civil day keys of the dated week (#210), synced: optional text, with no
/// uniqueness constraint (CloudKit refuses them). An earlier row keeps its dates and gets its keys at repair.
@Test func v15OnlyAddsTheScheduledDayKeys() {
    let v14 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV14.self)))
    let v15 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV15.self)))
    #expect(v14.subtracting(v15).isEmpty)
    let added = v15.subtracting(v14)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredScheduledDay.dayKey", "StoredScheduledDay.movedFromDayKey"])
    #expect(added.allSatisfy { $0.contains("Optional<String>") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v16SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV16.self), against: "schema-v16")
}

/// V16 only adds the profile weight goal, synced: an optional number, with no uniqueness constraint (CloudKit
/// refuses them).
@Test func v16OnlyAddsTheTargetWeight() {
    let v15 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV15.self)))
    let v16 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV16.self)))
    #expect(v15.subtracting(v16).isEmpty)
    let added = v16.subtracting(v15)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) }) == ["StoredProfile.targetWeightKg"])
    #expect(added.allSatisfy { $0.contains("Optional<Double>") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v17SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV17.self), against: "schema-v17")
}

/// V17 only adds the synced model of the pains during the year: no existing field moves, each added field
/// is optional or has a default value (CloudKit), with no uniqueness constraint.
@Test func v17OnlyAddsThePainEpisodes() {
    let v16 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV16.self)))
    let v17 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV17.self)))
    #expect(v16.subtracting(v17).isEmpty)
    let added = v17.subtracting(v16)
    #expect(Set(added.compactMap { $0.split(separator: ".").first.map(String.init) }) == ["StoredPainEpisode"])
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredPainEpisode.area", "StoredPainEpisode.createdAt", "StoredPainEpisode.deletedAt", "StoredPainEpisode.healedAt",
            "StoredPainEpisode.id", "StoredPainEpisode.intensity", "StoredPainEpisode.lastAskedAt", "StoredPainEpisode.startedAt",
            "StoredPainEpisode.updatedAt"])
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v18SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV18.self), against: "schema-v18")
}

/// V18 only adds the program block (#247), synced: its duration and first Monday, optional, with no uniqueness
/// constraint (CloudKit refuses them). An earlier program reads back with no block.
@Test func v18OnlyAddsTheProgramBlock() {
    let v17 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV17.self)))
    let v18 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV18.self)))
    #expect(v17.subtracting(v18).isEmpty)
    let added = v18.subtracting(v17)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredProgram.blockStartDayKey", "StoredProgram.blockWeeks"])
    #expect(added.allSatisfy { $0.contains("Optional<") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v19SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV19.self), against: "schema-v19")
}

/// V19 only adds the favorite of the exercise settings, synced: a boolean false by default, with no uniqueness constraint
/// (CloudKit refuses them). An earlier setting reads back with no favorite.
@Test func v19OnlyAddsTheFavorite() {
    let v18 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV18.self)))
    let v19 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV19.self)))
    #expect(v18.subtracting(v19).isEmpty)
    let added = v19.subtracting(v18)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) }) == ["StoredExerciseSettings.isFavorite"])
    #expect(added.allSatisfy { $0.contains("Bool") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v20SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV20.self), against: "schema-v20")
}

/// V20 only adds the distance of the sets (cardio), synced: an optional real, with no uniqueness constraint (CloudKit
/// refuses them). An earlier set reads back with no distance.
@Test func v20OnlyAddsTheSetDistance() {
    let v19 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV19.self)))
    let v20 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV20.self)))
    #expect(v19.subtracting(v20).isEmpty)
    let added = v20.subtracting(v19)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) }) == ["StoredWorkoutSet.distanceMeters"])
    #expect(added.allSatisfy { $0.contains("Optional<Double>") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v21SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV21.self), against: "schema-v21")
}

/// V21 only adds the profile's training breaks, synced: optional JSON data, without a uniqueness constraint (CloudKit refuses
/// them). A profile from before reads back without any break.
@Test func v21OnlyAddsTheTrainingBreaks() {
    let v20 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV20.self)))
    let v21 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV21.self)))
    #expect(v20.subtracting(v21).isEmpty)
    let added = v21.subtracting(v20)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) }) == ["StoredProfile.trainingBreaks"])
    #expect(added.allSatisfy { $0.contains("Optional<Data>") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func v22SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV22.self), against: "schema-v22")
}

/// V22 only adds the mixed circuit of the routine day, synced: optional JSON data, without a uniqueness constraint (CloudKit
/// refuses them), and the local draft of the mixed day in progress. A day from before reads back without a circuit.
@Test func v22OnlyAddsTheMixedCircuitAndTheDraft() {
    let v21 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV21.self)))
    let v22 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV22.self)))
    #expect(v21.subtracting(v22).isEmpty)
    let added = v22.subtracting(v21)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) })
        == ["StoredMixedDraft.id", "StoredMixedDraft.payload", "StoredMixedDraft.updatedAt", "StoredRoutineDay.mixedCircuit"])
    let circuit = added.filter { $0.hasPrefix("StoredRoutineDay.") }
    #expect(circuit.allSatisfy { $0.contains("Optional<Data>") && !$0.contains("unique") })
}

@Test func v23SchemaMatchesItsFingerprint() throws {
    try checkFingerprint(of: Schema(versionedSchema: PulseSchemaV23.self), against: "schema-v23")
}

/// V23 only adds the activity type of a session, synced: an optional string, without a uniqueness constraint (CloudKit refuses
/// them). A session from before reads back without any activity type.
@Test func v23OnlyAddsTheActivityType() {
    let v22 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV22.self)))
    let v23 = Set(SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV23.self)))
    #expect(v22.subtracting(v23).isEmpty)
    let added = v23.subtracting(v22)
    #expect(Set(added.compactMap { $0.split(separator: ":").first.map(String.init) }) == ["StoredWorkoutSession.activityType"])
    #expect(added.allSatisfy { $0.contains("Optional<String>") })
    #expect(!added.contains { $0.contains("unique") })
}

@Test func fingerprintNamesTheInverseOfEachRelationship() {
    let lines = SchemaFingerprint.lines(Schema(versionedSchema: PulseSchemaV2.self))
    #expect(lines.contains { $0.hasPrefix("StoredProgram.days -> StoredRoutineDay") && $0.contains("inverse: program") })
    #expect(lines.contains { $0.hasPrefix("StoredRoutineDay.program -> StoredProgram") && $0.contains("inverse: days") })
    #expect(lines.contains { $0.hasPrefix("StoredWorkoutSession.sets -> StoredWorkoutSet") && $0.contains("inverse: session") })
}

@Test func fingerprintListsAttributeOptions() {
    let lines = SchemaFingerprint.lines(Schema([FingerprintProbe.self]))
    #expect(lines.contains { $0.hasPrefix("FingerprintProbe.blob:") && $0.contains("externalStorage") })
}

/// Compares the fingerprint with the reference file, or writes it next to the sources with `PULSE_WRITE_SCHEMA_FIXTURES=1`.
private func checkFingerprint(of schema: Schema, against name: String, filePath: String = #filePath) throws {
    let contents = SchemaFingerprint.fileContents(schema)
    if ProcessInfo.processInfo.environment["PULSE_WRITE_SCHEMA_FIXTURES"] == "1" {
        let directory = URL(fileURLWithPath: filePath).deletingLastPathComponent().appending(path: "Fixtures", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try contents.write(to: directory.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
        return
    }
    guard let url = Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures") else {
        Issue.record("Reference file \(name).txt not found. \(drift)")
        return
    }
    let expected = try String(contentsOf: url, encoding: .utf8)
    #expect(contents == expected, Comment(rawValue: drift))
}
