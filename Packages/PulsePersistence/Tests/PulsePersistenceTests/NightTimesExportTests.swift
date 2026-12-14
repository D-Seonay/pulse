import Foundation
import PulseDomain
@testable import PulsePersistence
import Testing

private func night(wakingOn day: Date, asleepAt bedtime: (Int, Int), wakeAt wake: (Int, Int)) throws -> NightSleep {
    let cal = Fixed.calendar
    // Un coucher avant midi tombe le jour du réveil (après minuit), sinon la veille.
    let bedDay = bedtime.0 < 12 ? day : cal.date(byAdding: .day, value: -1, to: day)
    let start = try #require(bedDay.flatMap { cal.date(bySettingHour: bedtime.0, minute: bedtime.1, second: 0, of: $0) })
    let end = try #require(cal.date(bySettingHour: wake.0, minute: wake.1, second: 0, of: day))
    return NightSleep(day: day, fellAsleep: start, wokeUp: end, segments: [], otherBlocks: [], asleepMinutes: 420, deepMinutes: 0,
                      coreMinutes: 0, remMinutes: 0, unspecifiedMinutes: 420, awakeMinutes: 0, awakenings: 0, hasStages: false)
}

@Test func nightTimesLandOnTheScoreOfTheirWakeDay() throws {
    let cal = Fixed.calendar
    let today = cal.startOfDay(for: Fixed.t0)
    let yesterday = try #require(cal.date(byAdding: .day, value: -1, to: today))
    let lastNight = try night(wakingOn: today, asleepAt: (23, 40), wakeAt: (7, 5))
    // Le score du jour porte une heure dans la journée : le rattachement se fait au jour civil.
    let scored = [Sample.recovery(day: today.addingTimeInterval(9 * 3600)), Sample.recovery(day: yesterday)]
    let filled = NightTimesJoin.fill(scored, with: [lastNight], calendar: cal)
    #expect(filled[0].fellAsleep == lastNight.fellAsleep && filled[0].wokeUp == lastNight.wokeUp)
    // Pas de nuit dans le cache pour hier : heures vides.
    #expect(filled[1].fellAsleep == nil && filled[1].wokeUp == nil)
}

/// Un score écrit à Tokyo porte minuit de Tokyo, la veille à 16 h à Paris : rattaché par sa clé de jour, il prend la nuit de
/// son jour civil, pas celle de la veille (#291).
@Test func aScoreWrittenInAnotherTimeZoneTakesTheNightOfItsDayKey() throws {
    let cal = Fixed.calendar
    let today = cal.startOfDay(for: Fixed.t0)
    let yesterday = try #require(cal.date(byAdding: .day, value: -1, to: today))
    var tokyo = Calendar(identifier: .gregorian)
    tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let parts = cal.dateComponents([.year, .month, .day], from: today)
    let tokyoMidnight = try #require(tokyo.date(from: parts))
    let recovery = Sample.recovery(day: tokyoMidnight)
    let lastNight = try night(wakingOn: today, asleepAt: (23, 40), wakeAt: (7, 5))
    let nightBefore = try night(wakingOn: yesterday, asleepAt: (22, 50), wakeAt: (6, 30))
    let keys = [recovery.id: DayKey.key(for: today, calendar: cal)]
    let filled = NightTimesJoin.fill([recovery], keys: keys, with: [nightBefore, lastNight], calendar: cal)
    #expect(filled[0].wokeUp == lastNight.wokeUp)
}

@Test func csvExportCarriesBedtimeAndWakeTimeOfEachNight() async throws {
    let box = try ModelContainerBox()
    try await SampleDataSeeder(container: box.container, calendar: Fixed.calendar).seed(now: Fixed.t0)
    let today = Fixed.calendar.startOfDay(for: Fixed.t0)
    let lastNight = try night(wakingOn: today, asleepAt: (0, 45), wakeAt: (8, 10))
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let exporter = SwiftDataExporter(container: box.container, appVersion: "1.0 (1)", contentVersion: "1.0.0",
                                     exerciseNames: { _ in nil }, directory: directory,
                                     timeZone: Fixed.calendar.timeZone, nights: { [lastNight] })
    _ = try await exporter.exportCSVArchive()
    let folder = try #require(exporter.lastCSVDirectory(in: directory))
    let text = try String(contentsOf: folder.appendingPathComponent("daily_recoveries.csv"), encoding: .utf8)
    let lines = text.split(separator: "\n").map(String.init)
    let header = try #require(lines.first).split(separator: ",").map(String.init)
    #expect(lines[0].contains("awake_minutes,fell_asleep_at,woke_up_at,"))
    let asleep = try #require(header.firstIndex(of: "fell_asleep_at"))
    let woke = try #require(header.firstIndex(of: "woke_up_at"))
    let cells = lines.dropFirst().map { $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }
    // Une nuit d'avant le jour de l'export (sa veille ne l'est pas) : une seule ligne porte des heures.
    #expect(cells.filter { !$0[asleep].isEmpty }.count == 1)
    let filled = try #require(cells.first { !$0[asleep].isEmpty })
    // L'heure locale avec son décalage (Paris en novembre) : un coucher à 00:45 se lit tel quel.
    let dayStamp = ExportNaming.dayStamp(today, timeZone: Fixed.calendar.timeZone)
    #expect(filled[asleep] == "\(dayStamp)T00:45:00+01:00")
    #expect(filled[woke] == "\(dayStamp)T08:10:00+01:00")
    let readme = try String(contentsOf: folder.appendingPathComponent("README.txt"), encoding: .utf8)
    #expect(readme.contains("heures d'endormissement et de réveil"))
}

@Test func jsonExportCarriesNightTimesOnTheScore() async throws {
    let box = try ModelContainerBox()
    try await SampleDataSeeder(container: box.container, calendar: Fixed.calendar).seed(now: Fixed.t0)
    let lastNight = try night(wakingOn: Fixed.calendar.startOfDay(for: Fixed.t0), asleepAt: (23, 30), wakeAt: (7, 0))
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let exporter = SwiftDataExporter(container: box.container, appVersion: "1.0 (1)", contentVersion: "1.0.0",
                                     exerciseNames: { _ in nil }, directory: directory,
                                     timeZone: Fixed.calendar.timeZone, nights: { [lastNight] })
    let url = try await exporter.exportJSON()
    let document = try ExportCoding.decoder().decode(ExportDocument.self, from: Data(contentsOf: url))
    let withTimes = document.dailyRecoveries.filter { $0.fellAsleep != nil }
    #expect(withTimes.count == 1)
    #expect(withTimes.first?.fellAsleep == lastNight.fellAsleep && withTimes.first?.wokeUp == lastNight.wokeUp)
}

/// Frontière M8 : l'endormissement et le réveil ne s'enregistrent jamais, même posés sur un score qu'on sauvegarde.
@Test func savedScoreNeverKeepsNightTimes() async throws {
    let box = try ModelContainerBox()
    let repo = SwiftDataRecoveryRepository(modelContainer: box.container, calendar: Fixed.calendar)
    var recovery = Sample.recovery()
    recovery.fellAsleep = Fixed.t0.addingTimeInterval(-8 * 3600)
    recovery.wokeUp = Fixed.t0
    try await repo.save(recovery)
    let loaded = try await repo.dailyRecoveries(from: Fixed.t0.addingTimeInterval(-86_400), to: Fixed.t0.addingTimeInterval(86_400))
    #expect(loaded.count == 1 && loaded.allSatisfy { $0.fellAsleep == nil && $0.wokeUp == nil })
}
