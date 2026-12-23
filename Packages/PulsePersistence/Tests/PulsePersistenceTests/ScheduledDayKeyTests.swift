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

/// Midnight of a day in November 2026 in `calendar`; the 27th by default.
private func midnight(_ day: Int = 27, in calendar: Calendar) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 11, day: day)) ?? .distantPast
}

private func line(on date: Date, program: UUID?, title: String = "Legs", status: ScheduledDayStatus = .planned,
                  movedFrom: Date? = nil) -> ScheduledDay {
    ScheduledDay(date: date, programID: program, routineDayID: UUID(), title: title, kind: .strength, status: status,
                 movedFromDate: movedFrom, moveReason: movedFrom == nil ? nil : .user, createdAt: Fixed.t1, updatedAt: Fixed.t1)
}

/// The scenario of issue #210: a moved session and a validated session in Paris, read back after a flight west. They
/// stay on their civil day, and so does the original day of the move; the day before stays empty.
@Test func aWeekWrittenInParisKeepsItsDaysInNewYork() async throws {
    let container = try TestContainer.make()
    let program = UUID()
    let inParis = SwiftDataScheduledDayRepository(modelContainer: container, calendar: paris)
    let moved = line(on: midnight(27, in: paris), program: program, title: "Push", movedFrom: midnight(25, in: paris))
    var validated = line(on: midnight(28, in: paris), program: program, title: "Course", status: .completed)
    validated.validatedManually = true
    validated.sessionID = UUID()
    try await inParis.save(moved)
    try await inParis.save(validated)

    let inNewYork = SwiftDataScheduledDayRepository(modelContainer: container, calendar: newYork)
    let week = try await inNewYork.days(from: midnight(23, in: newYork), to: midnight(30, in: newYork))
    #expect(week.map(\.id) == [moved.id, validated.id])
    #expect(week.map(\.date) == [midnight(27, in: newYork), midnight(28, in: newYork)])
    #expect(week[0].movedFromDate == midnight(25, in: newYork) && week[0].moveReason == .user && week[0].title == "Push")
    #expect(week[1].status == .completed && week[1].validatedManually && week[1].sessionID == validated.sessionID)
    // Today, the 27th in New York, reads alone; the day before, where the row fell before the key, stays empty.
    #expect(try await inNewYork.days(from: midnight(27, in: newYork), to: midnight(28, in: newYork)).map(\.id) == [moved.id])
    #expect(try await inNewYork.days(from: midnight(26, in: newYork), to: midnight(27, in: newYork)).isEmpty)

    // Saved again in New York (a swap, a validation), the row stays the same, on the same civil day.
    var edited = week[0]
    edited.status = .completed
    try await inNewYork.save(edited)
    let rows = try ModelContext(container).fetch(FetchDescriptor<StoredScheduledDay>(sortBy: [SortDescriptor(\.dayKey)]))
    #expect(rows.map(\.dayKey) == ["2026-11-27", "2026-11-28"] && rows.allSatisfy { $0.deletedAt == nil })
    #expect(rows.first?.movedFromDayKey == "2026-11-25" && rows.first?.date == midnight(27, in: newYork))
    let back = try await inParis.days(from: midnight(27, in: paris), to: midnight(28, in: paris))
    #expect(back.map(\.status) == [.completed] && back.first?.movedFromDate == midnight(25, in: paris))
}

/// Two offline devices each wrote the same day of the same program: the most recent row reads alone, and the
/// next save of the day marks the other deleted. The row of another program, on the same day, is not a duplicate.
@Test func twoDevicesWritingTheSameScheduledDayReadAsOne() async throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let (program, other) = (UUID(), UUID())
    for (title, updatedAt) in [("Ancienne", Fixed.t1), ("Récente", Fixed.t2)] {
        let row = StoredScheduledDay(line(on: midnight(in: paris), program: program, title: title))
        row.dayKey = "2026-11-27"
        row.updatedAt = updatedAt
        context.insert(row)
    }
    let foreign = StoredScheduledDay(line(on: midnight(in: paris), program: other, title: "Autre programme"))
    foreign.dayKey = "2026-11-27"
    context.insert(foreign)
    try context.save()

    let repo = SwiftDataScheduledDayRepository(modelContainer: container, calendar: paris)
    let range = (from: midnight(in: paris), to: midnight(28, in: paris))
    var read = try await repo.days(from: range.from, to: range.to)
    #expect(Set(read.map(\.title)) == ["Récente", "Autre programme"])

    var recent = try #require(read.first { $0.title == "Récente" })
    recent.status = .completed
    try await repo.save(recent)
    read = try await repo.days(from: range.from, to: range.to)
    #expect(Set(read.map(\.title)) == ["Récente", "Autre programme"])
    let after = ModelContext(container)
    let deleted = try after.fetch(FetchDescriptor<StoredScheduledDay>(predicate: #Predicate { $0.deletedAt != nil }))
    #expect(deleted.map(\.title) == ["Ancienne"])
    #expect(try after.fetchCount(FetchDescriptor<StoredScheduledDay>()) == 3)
}

/// The repair gives keys to the rows from before V15 written at midnight from here and keeps only the most recent of each
/// day and program; run again, it no longer changes anything.
@Test func theRepairKeysOldScheduledDaysAndKeepsTheNewest() throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let program = UUID()
    let older = StoredScheduledDay(line(on: midnight(in: paris), program: program, title: "Ancienne"))
    older.updatedAt = Fixed.t1
    let newer = StoredScheduledDay(line(on: midnight(in: paris), program: program, title: "Récente",
                                        movedFrom: midnight(26, in: paris)))
    newer.updatedAt = Fixed.t2
    let otherDay = StoredScheduledDay(line(on: midnight(28, in: paris), program: program, title: "Lendemain"))
    let otherProgram = StoredScheduledDay(line(on: midnight(in: paris), program: nil, title: "Sans programme"))
    for row in [older, newer, otherDay, otherProgram] { context.insert(row) }
    try context.save()

    #expect(try DayKeyRepair.run(in: context, calendar: paris, now: Fixed.t2.addingTimeInterval(60)))
    let live = try context.fetch(FetchDescriptor<StoredScheduledDay>(predicate: #Predicate { $0.deletedAt == nil }))
    #expect(Set(live.map(\.title)) == ["Récente", "Lendemain", "Sans programme"])
    #expect(live.allSatisfy { $0.dayKey != nil } && newer.movedFromDayKey == "2026-11-26")
    #expect(older.deletedAt != nil && older.title == "Ancienne")
    #expect(try !DayKeyRepair.run(in: context, calendar: paris, now: Fixed.t2.addingTimeInterval(120)))
}

/// A row from before V15, with no key, written at Paris midnight: in New York it reads back on the 27th (estimate), the repair
/// gives it no key, and saving it again without changing its day does not write one either. Back in Paris, it takes it.
@Test func anOldScheduledDayWithoutKeyIsReadButNotKeyedFromAGuess() async throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let program = UUID()
    let old = line(on: midnight(in: paris), program: program, title: "Avant la V15", movedFrom: midnight(25, in: paris))
    context.insert(StoredScheduledDay(old))
    try context.save()

    let inNewYork = SwiftDataScheduledDayRepository(modelContainer: container, calendar: newYork)
    var read = try #require(try await inNewYork.days(from: midnight(in: newYork), to: midnight(28, in: newYork)).first)
    #expect(read.id == old.id && read.date == midnight(in: newYork) && read.movedFromDate == midnight(25, in: newYork))
    #expect(try !DayKeyRepair.run(in: context, calendar: newYork, now: Fixed.t2))
    read.status = .completed
    try await inNewYork.save(read)
    var row = try #require(try ModelContext(container).fetch(FetchDescriptor<StoredScheduledDay>()).first)
    #expect(row.status == ScheduledDayStatus.completed.rawValue)
    #expect(row.dayKey == nil && row.date == midnight(in: paris))
    #expect(row.movedFromDayKey == nil && row.movedFromDate == midnight(25, in: paris))

    // Moved to another day, the row takes the key of that day: that one is sure.
    read.date = midnight(28, in: newYork)
    try await inNewYork.save(read)
    row = try #require(try ModelContext(container).fetch(FetchDescriptor<StoredScheduledDay>()).first)
    #expect(row.dayKey == "2026-11-28" && row.date == midnight(28, in: newYork) && row.movedFromDayKey == nil)

    let repair = ModelContext(container)
    #expect(try DayKeyRepair.run(in: repair, calendar: paris, now: Fixed.t2))
    #expect(try repair.fetch(FetchDescriptor<StoredScheduledDay>()).first?.movedFromDayKey == "2026-11-25")
}

/// An iPhone set to the Buddhist calendar writes the same key as a Gregorian iPad, and the two share the row.
@Test func aBuddhistDeviceAndAGregorianDeviceShareTheirScheduledDays() async throws {
    var buddhist = Calendar(identifier: .buddhist)
    buddhist.timeZone = paris.timeZone
    let container = try TestContainer.make()
    let onPhone = SwiftDataScheduledDayRepository(modelContainer: container, calendar: buddhist)
    let saved = line(on: midnight(in: paris), program: UUID())
    try await onPhone.save(saved)
    #expect(try ModelContext(container).fetch(FetchDescriptor<StoredScheduledDay>()).map(\.dayKey) == ["2026-11-27"])
    let onPad = SwiftDataScheduledDayRepository(modelContainer: container, calendar: paris)
    #expect(try await onPad.days(from: midnight(in: paris), to: midnight(28, in: paris)).map(\.id) == [saved.id])
    #expect(try await onPhone.days(from: midnight(in: paris), to: midnight(28, in: paris)).map(\.date) == [midnight(in: paris)])
}

/// Two offline devices: the iPhone swaps two days (user row), then the iPad writes a rule row
/// on the same day. The user row prevails although older: the day stays locked. The repair marks
/// the rule row deleted, and saving the rule row again does not remove the user's.
@Test func aUserLineOutranksANewerRuleLineOfTheSameDay() async throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let program = UUID()
    let user = StoredScheduledDay(line(on: midnight(in: paris), program: program, title: "Échange", movedFrom: midnight(26, in: paris)))
    user.dayKey = "2026-11-27"
    user.updatedAt = Fixed.t1
    var ruleLine = line(on: midnight(in: paris), program: program, title: "Règle")
    ruleLine.moveReason = .antiInterferenceRestDay
    let rule = StoredScheduledDay(ruleLine)
    rule.dayKey = "2026-11-27"
    rule.updatedAt = Fixed.t2
    context.insert(user)
    context.insert(rule)
    try context.save()

    let repo = SwiftDataScheduledDayRepository(modelContainer: container, calendar: paris)
    let range = (from: midnight(in: paris), to: midnight(28, in: paris))
    #expect(try await repo.days(from: range.from, to: range.to).map(\.title) == ["Échange"])
    try await repo.save(ruleLine)
    #expect(try await repo.days(from: range.from, to: range.to).map(\.title) == ["Échange"])
    #expect(try ModelContext(container).fetchCount(FetchDescriptor<StoredScheduledDay>(predicate: #Predicate { $0.deletedAt == nil })) == 2)

    let repair = ModelContext(container)
    #expect(try DayKeyRepair.run(in: repair, calendar: paris, now: Date()))
    let live = try repair.fetch(FetchDescriptor<StoredScheduledDay>(predicate: #Predicate { $0.deletedAt == nil }))
    #expect(live.map(\.title) == ["Échange"])
}

/// A duplicate of rule rows whose oldest is validated by hand, or linked to a completed session: it prevails, at
/// read time as at repair time.
@Test func aValidatedLineOutranksANewerRuleLine() async throws {
    for linked in [false, true] {
        let container = try TestContainer.make()
        let context = ModelContext(container)
        let program = UUID()
        var validatedLine = line(on: midnight(in: paris), program: program, title: "Validée", status: .completed)
        validatedLine.moveReason = .antiInterferenceAfterHeavyLegs
        validatedLine.validatedManually = !linked
        validatedLine.sessionID = linked ? UUID() : nil
        let validated = StoredScheduledDay(validatedLine)
        validated.updatedAt = Fixed.t1
        var ruleLine = line(on: midnight(in: paris), program: program, title: "Règle")
        ruleLine.moveReason = .antiInterferenceAfterHeavyLegs
        let rule = StoredScheduledDay(ruleLine)
        rule.updatedAt = Fixed.t2
        context.insert(validated)
        context.insert(rule)
        try context.save()

        let repo = SwiftDataScheduledDayRepository(modelContainer: container, calendar: paris)
        #expect(try await repo.days(from: midnight(in: paris), to: midnight(28, in: paris)).map(\.title) == ["Validée"])
        #expect(try DayKeyRepair.run(in: context, calendar: paris, now: Fixed.t2.addingTimeInterval(60)))
        #expect(validated.deletedAt == nil && rule.deletedAt != nil)
    }
}

/// Two rows that both hold their day (#291): the iPad validates the day by hand, the iPhone, offline, swaps another session
/// onto it afterwards. The validated row wins although older, when read and when repaired: the swap does not erase it.
@Test func aValidatedLineOutranksANewerUserSwap() async throws {
    let container = try TestContainer.make()
    let context = ModelContext(container)
    let program = UUID()
    var validatedLine = line(on: midnight(in: paris), program: program, title: "Validated", status: .completed)
    validatedLine.validatedManually = true
    let validated = StoredScheduledDay(validatedLine)
    validated.dayKey = "2026-11-27"
    validated.updatedAt = Fixed.t1
    let swap = StoredScheduledDay(line(on: midnight(in: paris), program: program, title: "Swap", movedFrom: midnight(26, in: paris)))
    swap.dayKey = "2026-11-27"
    swap.updatedAt = Fixed.t2
    context.insert(validated)
    context.insert(swap)
    try context.save()

    let repo = SwiftDataScheduledDayRepository(modelContainer: container, calendar: paris)
    #expect(try await repo.days(from: midnight(in: paris), to: midnight(28, in: paris)).map(\.title) == ["Validated"])
    #expect(try DayKeyRepair.run(in: context, calendar: paris, now: Fixed.t2.addingTimeInterval(60)))
    #expect(validated.deletedAt == nil && swap.deletedAt != nil)
}
