import Foundation
@testable import PulseDomain
import Testing

@Suite("Allure cible d'une course")
struct RunPaceTargetTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        return calendar
    }()
    private let now = Date(timeIntervalSince1970: 1_796_000_000)

    private func daysAgo(_ days: Int) -> Date {
        now.addingTimeInterval(-Double(days) * 86_400)
    }

    /// Un 5 km en 25:00 : allure 5 km de 5:00/km.
    private var fiveK: RunPaceEffort { RunPaceEffort(meters: 5_000, seconds: 1_500, date: daysAgo(10)) }

    @Test("Riegel : un 5 km reste lui-même, un 10 km se ramène à 5 km avec l'exposant 1,06")
    func riegelEquivalent() {
        #expect(fiveK.fiveKSeconds == 1_500)
        #expect(fiveK.fiveKPace == 300)
        let tenK = RunPaceEffort(meters: 10_000, seconds: 3_000, date: now)
        // 3 000 × 0,5^1,06 ≈ 1 438,9 s.
        #expect(abs(tenK.fiveKSeconds - 3_000 * pow(0.5, 1.06)) < 0.001)
        #expect(Int(tenK.fiveKSeconds.rounded()) == 1_439)
    }

    @Test("le meilleur effort : le plus rapide ramené à 5 km, dans les 180 derniers jours, plausible et d'au moins 3 km")
    func bestEffortInWindow() {
        let recentTenK = RunPaceEffort(meters: 10_000, seconds: 3_000, date: daysAgo(30))
        let oldFast = RunPaceEffort(meters: 5_000, seconds: 1_200, date: daysAgo(181))
        let tooShort = RunPaceEffort(meters: 2_000, seconds: 400, date: daysAgo(2))
        let glitch = RunPaceEffort(meters: 5_000, seconds: 600, date: daysAgo(3))
        let future = RunPaceEffort(meters: 5_000, seconds: 1_300, date: now.addingTimeInterval(3_600))
        let best = RunPaceEffort.best(of: [fiveK, recentTenK, oldFast, tooShort, glitch, future], now: now, calendar: calendar)
        #expect(best == recentTenK)
        #expect(RunPaceEffort.best(of: [oldFast, tooShort, glitch], now: now, calendar: calendar) == nil)
        #expect(RunPaceEffort.best(of: [], now: now, calendar: calendar) == nil)
    }

    @Test("à temps équivalent égal, l'effort le plus récent l'emporte")
    func tieKeepsMostRecent() {
        let older = RunPaceEffort(meters: 5_000, seconds: 1_500, date: daysAgo(40))
        #expect(RunPaceEffort.best(of: [older, fiveK], now: now, calendar: calendar) == fiveK)
    }

    @Test("sortie facile ou longue : allure 5 km + 60 à + 90 s/km, base arrondie à 5 s")
    func easyAndLongRange() throws {
        let easy = try #require(RunPaceTarget.make(runType: .easy, intervals: nil, source: fiveK, eased: false))
        #expect(easy.kind == .steady)
        #expect(easy.range == RunPaceRange(fastest: 360, slowest: 390))
        #expect(!easy.isEased)
        #expect(easy.source == fiveK)
        let long = try #require(RunPaceTarget.make(runType: .long, intervals: nil, source: fiveK, eased: false))
        #expect(long.range == easy.range)
        // 24:32 sur 5 km : 294,4 s/km, base 295.
        let odd = RunPaceEffort(meters: 5_000, seconds: 1_472, date: daysAgo(1))
        #expect(RunPaceTarget.make(runType: .easy, intervals: nil, source: odd, eased: false)?.range
            == RunPaceRange(fastest: 355, slowest: 385))
    }

    @Test("en fatigue modérée, la fourchette facile glisse de 10 s/km")
    func fatigueShiftsEasyRange() throws {
        let eased = try #require(RunPaceTarget.make(runType: .long, intervals: nil, source: fiveK, eased: true))
        #expect(eased.range == RunPaceRange(fastest: 370, slowest: 400))
        #expect(eased.isEased)
    }

    @Test("efforts courts à l'allure 5 km, efforts longs à l'allure 10 km, ± 5 s/km")
    func intervalRanges() throws {
        let short = IntervalWorkout(warmupMinutes: 10, repetitions: 6, effort: .meters(400), recoverySeconds: 90, cooldownMinutes: 10)
        let target = try #require(RunPaceTarget.make(runType: .intervals, intervals: short, source: fiveK, eased: true))
        #expect(target.kind == .effort)
        #expect(target.range == RunPaceRange(fastest: 295, slowest: 305))
        #expect(!target.isEased)
        let limit = IntervalWorkout(warmupMinutes: 0, repetitions: 4, effort: .meters(1_200), recoverySeconds: 90, cooldownMinutes: 0)
        #expect(RunPaceTarget.make(runType: .intervals, intervals: limit, source: fiveK, eased: false)?.range.fastest == 295)
        let fiveMinutes = IntervalWorkout(warmupMinutes: 0, repetitions: 4, effort: .seconds(300), recoverySeconds: 90,
                                          cooldownMinutes: 0)
        #expect(RunPaceTarget.make(runType: .intervals, intervals: fiveMinutes, source: fiveK, eased: false)?.range.fastest == 295)
        // 300 × 1,04 = 312 s/km.
        let long = IntervalWorkout(warmupMinutes: 0, repetitions: 3, effort: .meters(2_000), recoverySeconds: 120, cooldownMinutes: 0)
        #expect(RunPaceTarget.make(runType: .intervals, intervals: long, source: fiveK, eased: false)?.range
            == RunPaceRange(fastest: 307, slowest: 317))
        let timed = IntervalWorkout(warmupMinutes: 0, repetitions: 3, effort: .seconds(480), recoverySeconds: 120, cooldownMinutes: 0)
        #expect(RunPaceTarget.make(runType: .intervals, intervals: timed, source: fiveK, eased: false)?.range.fastest == 307)
    }

    @Test("sans effort exploitable, sans type ou sans fractionné guidé : pas de cible")
    func noTarget() {
        #expect(RunPaceTarget.make(runType: .easy, intervals: nil, source: nil, eased: false) == nil)
        #expect(RunPaceTarget.make(runType: nil, intervals: nil, source: fiveK, eased: false) == nil)
        #expect(RunPaceTarget.make(runType: .intervals, intervals: nil, source: fiveK, eased: false) == nil)
        let walk = RunPaceEffort(meters: 5_000, seconds: 4_000, date: now)
        #expect(RunPaceTarget.make(runType: .easy, intervals: nil, source: walk, eased: false) == nil)
    }

    @Test("la fourchette s'écrit en chrono, par km ou par mile")
    func rangeText() {
        let metric = PulseUnits(weightUnit: .kg, measurementSystem: .metric, locale: Locale(identifier: "fr_FR"))
        #expect(metric.paceRange(fastest: 370, slowest: 400) == "6:10\u{2013}6:40 /km")
        #expect(metric.paceRange(fastest: 245, slowest: 305) == "4:05\u{2013}5:05 /km")
        let imperial = PulseUnits(weightUnit: .kg, measurementSystem: .us, locale: Locale(identifier: "en_US"))
        // 370 s/km ≈ 595 s/mi, 400 s/km ≈ 644 s/mi.
        #expect(imperial.paceRange(fastest: 370, slowest: 400) == "9:55\u{2013}10:44 /mi")
    }

    @Test("le départ garde sa cible en JSON ; un brouillon d'avant la cible se relit sans elle")
    func launchCarriesTargetAndOldDraftsDecode() throws {
        let target = RunPaceTarget(kind: .steady, range: RunPaceRange(fastest: 360, slowest: 390), source: fiveK, isEased: true)
        let launch = RunLaunch(title: "Sortie longue", runType: .long, targetMinutes: 50, paceTarget: target)
        #expect(try JSONDecoder().decode(RunLaunch.self, from: JSONEncoder().encode(launch)) == launch)

        let draft = RunDraft(sessionID: UUID(), launch: RunLaunch(title: "Footing", runType: .easy, targetMinutes: 30),
                             startedAt: Date(timeIntervalSince1970: 1_000), updatedAt: Date(timeIntervalSince1970: 1_010))
        var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any])
        var launchObject = try #require(object["launch"] as? [String: Any])
        #expect(launchObject["paceTarget"] == nil)
        launchObject["paceTarget"] = nil
        object["launch"] = launchObject
        let decoded = try JSONDecoder().decode(RunDraft.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded == draft)
        #expect(decoded.launch.paceTarget == nil)
    }
}
