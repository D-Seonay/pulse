import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// The export reads the « une par jour » and « une par exercice » rows like the app (#291): a duplicate left by two devices
/// or an iCloud restore no longer appears in it.
@Suite struct ExportDeduplicationTests {
    private let bench = ExerciseReference.content(id: "bench-press-barbell")

    /// Two active settings for the same exercise, with contradictory favorites: the export keeps the most recent, the one the app reads.
    @Test func exerciseSettingsKeepTheMostRecentRowPerExercise() async throws {
        let container = try TestContainer.make()
        let context = ModelContext(container)
        let squat = ExerciseReference.content(id: "back-squat-barbell")
        context.insert(StoredExerciseSettings(ExerciseSettings(exercise: bench, isFavorite: true, createdAt: Fixed.t0,
                                                               updatedAt: Fixed.t1)))
        context.insert(StoredExerciseSettings(ExerciseSettings(exercise: bench, isFavorite: false, createdAt: Fixed.t0,
                                                               updatedAt: Fixed.t2)))
        context.insert(StoredExerciseSettings(ExerciseSettings(exercise: squat, isFavorite: true, createdAt: Fixed.t1,
                                                               updatedAt: Fixed.t1)))
        try context.save()
        let snapshot = try await ExportSnapshotLoader(modelContainer: container).snapshot()
        #expect(snapshot.exerciseSettings.map(\.exercise) == [bench, squat])
        #expect(snapshot.exerciseSettings.map(\.isFavorite) == [false, true])
    }

    /// Two rows of the dated week for the same day and the same program: only the one that is authoritative, at midnight of its day.
    @Test func scheduledDaysKeepTheRowThatHoldsTheDay() async throws {
        let container = try TestContainer.make()
        let context = ModelContext(container)
        let calendar = Calendar.current
        let program = UUID()
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 27)))
        for (title, updatedAt) in [("Ancienne", Fixed.t1), ("Récente", Fixed.t2)] {
            let row = StoredScheduledDay(ScheduledDay(date: day, programID: program, routineDayID: UUID(), title: title,
                                                      kind: .strength, status: .planned, createdAt: Fixed.t1,
                                                      updatedAt: updatedAt))
            row.dayKey = "2026-11-27"
            context.insert(row)
        }
        let other = StoredScheduledDay(ScheduledDay(date: day, programID: UUID(), routineDayID: UUID(), title: "Autre programme",
                                                    kind: .strength, status: .planned, createdAt: Fixed.t1, updatedAt: Fixed.t1))
        other.dayKey = "2026-11-27"
        context.insert(other)
        try context.save()
        let snapshot = try await ExportSnapshotLoader(modelContainer: container).snapshot()
        #expect(Set(snapshot.scheduledDays.map(\.title)) == ["Récente", "Autre programme"])
        #expect(snapshot.scheduledDays.allSatisfy { $0.date == day })
    }
}
