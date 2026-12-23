import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

private func calendar(_ identifier: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
    return calendar
}

private let paris = calendar("Europe/Paris")
private let newYork = calendar("America/New_York")

/// Midnight on November 27, 2026 (or a neighboring day) in `calendar`.
private func midnight(_ day: Int = 27, in calendar: Calendar) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 11, day: day)) ?? .distantPast
}

@Test func theKeyIsTheCivilDateOfTheCalendar() {
    #expect(DayKey.key(for: midnight(in: paris), calendar: paris) == "2026-11-27")
    // Midnight in Paris is still the 26th in New York.
    #expect(DayKey.key(for: midnight(in: paris), calendar: newYork) == "2026-11-26")
    #expect(DayKey.date(for: "2026-11-27", calendar: newYork) == midnight(in: newYork))
    #expect(DayKey.date(for: "2026-02-03", calendar: paris) == paris.date(from: DateComponents(year: 2026, month: 2, day: 3)))
    #expect(DayKey.date(for: "pas une date", calendar: paris) == nil)
}

/// A score and a check-in written in Paris read back in New York for the same civil day; the day's score rewritten in New York
/// replaces the Paris row instead of creating a second one.
@Test func aDayWrittenInParisIsTheSameDayInNewYork() async throws {
    let container = try TestContainer.make()
    let inParis = SwiftDataRecoveryRepository(modelContainer: container, calendar: paris)
    try await inParis.save(Sample.recovery(day: midnight(in: paris).addingTimeInterval(8 * 3_600), score: 60))
    try await inParis.save(Sample.checkIn(day: midnight(in: paris).addingTimeInterval(8 * 3_600)))

    let inNewYork = SwiftDataRecoveryRepository(modelContainer: container, calendar: newYork)
    let range = (from: midnight(in: newYork), to: midnight(28, in: newYork))
    let read = try await inNewYork.dailyRecoveries(from: range.from, to: range.to)
    #expect(read.map(\.score) == [60] && read.first?.day == midnight(in: newYork))
    #expect(read.first?.sdnnMs == 50)   // la lecture locale suit sa clé
    #expect(try await inNewYork.checkIns(from: range.from, to: range.to).map(\.day) == [midnight(in: newYork)])

    try await inNewYork.save(Sample.recovery(day: midnight(in: newYork).addingTimeInterval(7 * 3_600), score: 70))
    let context = ModelContext(container)
    let rows = try context.fetch(FetchDescriptor<StoredDailyRecovery>())
    #expect(rows.count == 1 && rows.first?.score == 70 && rows.first?.dayKey == "2026-11-27")
    #expect(try context.fetchCount(FetchDescriptor<StoredRecoveryReading>()) == 1)
    // The day before and the day after, in New York, stay empty.
    #expect(try await inNewYork.dailyRecoveries(from: midnight(26, in: newYork), to: midnight(in: newYork)).isEmpty)
    #expect(try await inNewYork.dailyRecoveries(from: midnight(28, in: newYork), to: midnight(29, in: newYork)).isEmpty)
}

/// Two offline devices each wrote the same day: iCloud brings back two rows. The most recent one is read alone, and the
/// next save of the day marks the other deleted (the mark goes to iCloud).
@Test func twoDevicesWritingTheSameDayReadAsOne() async throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    for (score, updatedAt) in [(55.0, Fixed.t1), (65.0, Fixed.t2)] {
        var recovery = Sample.recovery(day: midnight(in: paris), score: score)
        recovery.id = UUID()
        recovery.updatedAt = updatedAt
        let row = StoredDailyRecovery(recovery)
        row.dayKey = "2026-11-27"
        context.insert(row)
        var checkIn = Sample.checkIn(day: midnight(in: paris))
        checkIn.score = score
        checkIn.updatedAt = updatedAt
        let checkInRow = StoredCheckIn(checkIn)
        checkInRow.dayKey = "2026-11-27"
        context.insert(checkInRow)
    }
    try context.save()

    let repo = SwiftDataRecoveryRepository(modelContainer: container, calendar: paris)
    let range = (from: midnight(in: paris), to: midnight(28, in: paris))
    #expect(try await repo.dailyRecoveries(from: range.from, to: range.to).map(\.score) == [65])
    #expect(try await repo.checkIns(from: range.from, to: range.to).map(\.score) == [65])

    try await repo.save(Sample.recovery(day: midnight(in: paris), score: 80))
    try await repo.save(Sample.checkIn(day: midnight(in: paris)))
    let after = ModelContext(container)
    let live = try after.fetch(FetchDescriptor<StoredDailyRecovery>(predicate: #Predicate { $0.deletedAt == nil }))
    #expect(live.map(\.score) == [80])
    #expect(try after.fetchCount(FetchDescriptor<StoredDailyRecovery>(predicate: #Predicate { $0.deletedAt != nil })) == 1)
    #expect(try after.fetchCount(FetchDescriptor<StoredCheckIn>(predicate: #Predicate { $0.deletedAt == nil })) == 1)
}

/// The repair gives a key to rows from before V9 and keeps only the most recent of each day; run again, it
/// changes nothing more.
@Test func theRepairKeysOldRowsAndKeepsTheNewestOfEachDay() throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let older = StoredDailyRecovery(Sample.recovery(day: midnight(in: paris), score: 50))
    older.updatedAt = Fixed.t1
    var newerRecovery = Sample.recovery(day: midnight(in: paris), score: 75)
    newerRecovery.id = UUID()
    let newer = StoredDailyRecovery(newerRecovery)
    newer.updatedAt = Fixed.t2
    let otherDay = StoredDailyRecovery(Sample.recovery(day: midnight(26, in: paris), score: 40))
    context.insert(older)
    context.insert(newer)
    context.insert(otherDay)
    // `day` is unique in the local store: two readings of the same day have two midnights, here New York (with its key) and Paris.
    context.insert(StoredRecoveryReading(day: midnight(in: newYork), dayKey: "2026-11-27", from: Sample.recovery(), at: Fixed.t1))
    context.insert(StoredRecoveryReading(day: midnight(in: paris), from: Sample.recovery(), at: Fixed.t2))
    try context.save()

    #expect(try DayKeyRepair.run(in: context, calendar: paris, now: Fixed.t2.addingTimeInterval(60)))
    let live = try context.fetch(FetchDescriptor<StoredDailyRecovery>(predicate: #Predicate { $0.deletedAt == nil }))
    #expect(Set(live.map(\.score)) == [75, 40])
    #expect(live.allSatisfy { $0.dayKey != nil })
    #expect(older.deletedAt != nil)
    let readings = try context.fetch(FetchDescriptor<StoredRecoveryReading>())
    #expect(readings.count == 1 && readings.first?.updatedAt == Fixed.t2 && readings.first?.dayKey == "2026-11-27")
    #expect(try !DayKeyRepair.run(in: context, calendar: paris, now: Fixed.t2.addingTimeInterval(120)))
}

/// A row from before V9, without a key, written at Paris midnight: read and repaired in New York, it stays the 27th, not the 26th.
@Test func anOldRowWithoutKeyKeepsItsDayInAnotherTimeZone() async throws {
    #expect(DayKey.effective(nil, day: midnight(in: paris), calendar: paris) == "2026-11-27")
    #expect(DayKey.effective(nil, day: midnight(in: paris), calendar: newYork) == "2026-11-27")
    #expect(DayKey.effective(nil, day: midnight(in: newYork), calendar: paris) == "2026-11-27")
    #expect(DayKey.effective(nil, day: midnight(in: calendar("Asia/Tokyo")), calendar: newYork) == "2026-11-27")
    #expect(DayKey.effective("2026-11-26", day: midnight(in: paris), calendar: paris) == "2026-11-26")

    let container = try TestContainer.make()
    let context = ModelContext(container)
    context.insert(StoredDailyRecovery(Sample.recovery(day: midnight(in: paris), score: 61)))
    try context.save()
    let inNewYork = SwiftDataRecoveryRepository(modelContainer: container, calendar: newYork)
    let read = try await inNewYork.dailyRecoveries(from: midnight(in: newYork), to: midnight(28, in: newYork))
    #expect(read.map(\.score) == [61])
    // In New York, the row's day is only an estimate: the repair does not save a key, Paris will.
    #expect(try !DayKeyRepair.run(in: context, calendar: newYork, now: Fixed.t2))
    #expect(try context.fetch(FetchDescriptor<StoredDailyRecovery>()).map(\.dayKey) == [nil])
    #expect(try DayKeyRepair.run(in: context, calendar: paris, now: Fixed.t2))
    #expect(try context.fetch(FetchDescriptor<StoredDailyRecovery>()).map(\.dayKey) == ["2026-11-27"])
}

/// A row from before V9 written at Auckland midnight (UTC+13 in summer), on the 28th: seen from Paris, the estimate puts it on the 27th.
/// Neither the repair nor the save of the 27th in Paris gives it that key or marks it deleted.
@Test func aGuessedDayIsNeitherSavedNorDeduplicated() async throws {
    let auckland = calendar("Pacific/Auckland")
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let fromAuckland = StoredDailyRecovery(Sample.recovery(day: midnight(28, in: auckland), score: 44))
    fromAuckland.updatedAt = Fixed.t2
    var parisRecovery = Sample.recovery(day: midnight(in: paris), score: 66)
    parisRecovery.id = UUID()
    let inParis = StoredDailyRecovery(parisRecovery)
    inParis.dayKey = "2026-11-27"
    inParis.updatedAt = Fixed.t1
    context.insert(fromAuckland)
    context.insert(inParis)
    try context.save()

    #expect(try !DayKeyRepair.run(in: context, calendar: paris, now: Fixed.t2.addingTimeInterval(60)))
    #expect(fromAuckland.dayKey == nil && fromAuckland.deletedAt == nil && inParis.deletedAt == nil)

    let repo = SwiftDataRecoveryRepository(modelContainer: container, calendar: paris)
    try await repo.save(Sample.recovery(day: midnight(in: paris), score: 80))
    let after = ModelContext(container)
    let live = try after.fetch(FetchDescriptor<StoredDailyRecovery>(predicate: #Predicate { $0.deletedAt == nil }))
    #expect(Set(live.map(\.score)) == [44, 80])
    #expect(live.first { $0.score == 44 }?.dayKey == nil)
}

/// An iPhone set to the Buddhist or Japanese calendar writes the same key as a Gregorian iPad, and reads it back at the right midnight.
@Test func theKeyIgnoresTheDeviceCalendar() throws {
    for identifier in [Calendar.Identifier.buddhist, .japanese, .islamicUmmAlQura] {
        var device = Calendar(identifier: identifier)
        device.timeZone = paris.timeZone
        device.locale = Locale(identifier: "th_TH")
        #expect(DayKey.key(for: midnight(in: paris).addingTimeInterval(9 * 3_600), calendar: device) == "2026-11-27")
        #expect(DayKey.date(for: "2026-11-27", calendar: device) == midnight(in: paris))
        #expect(DayKey.effective(nil, day: midnight(in: paris), calendar: device) == "2026-11-27")
    }
}

/// A score saved on a device with the Buddhist calendar reads back and is replaced from a Gregorian device.
@Test func aBuddhistDeviceAndAGregorianDeviceShareTheirRows() async throws {
    var buddhist = Calendar(identifier: .buddhist)
    buddhist.timeZone = paris.timeZone
    let container = try TestContainer.make()
    let onPhone = SwiftDataRecoveryRepository(modelContainer: container, calendar: buddhist)
    try await onPhone.save(Sample.recovery(day: midnight(in: paris).addingTimeInterval(8 * 3_600), score: 60))
    let read = try await onPhone.dailyRecoveries(from: midnight(in: paris), to: midnight(28, in: paris))
    #expect(read.map(\.score) == [60] && read.first?.day == midnight(in: paris))

    let onPad = SwiftDataRecoveryRepository(modelContainer: container, calendar: paris)
    #expect(try await onPad.dailyRecoveries(from: midnight(in: paris), to: midnight(28, in: paris)).map(\.score) == [60])
    try await onPad.save(Sample.recovery(day: midnight(in: paris), score: 70))
    let rows = try ModelContext(container).fetch(FetchDescriptor<StoredDailyRecovery>())
    #expect(rows.count == 1 && rows.first?.dayKey == "2026-11-27" && rows.first?.score == 70)
}
