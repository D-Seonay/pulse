import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
@testable import StatsFeature
import Testing

private enum Texts {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .gmt
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()

    static func date(_ month: Int, _ day: Int, year: Int = 2026) -> Date {
        DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: year, month: month, day: day, hour: 12).date
            ?? .distantPast
    }

    static let today = date(11, 20)

    static func beaten(_ criterion: RecordCriterion, _ value: Double, previous: Double? = nil) -> BeatenCriterion {
        BeatenCriterion(criterion: criterion, value: value, previous: previous, weightKg: value, reps: 5, setID: UUID())
    }
}

/// Les textes de la vue Séances : écarts, catégories et objectifs.
struct StatsSessionsTextTests {
    @Test func rpeDeltaIsInPoints() {
        #expect(StatsText.rpeDelta(StatsComparison(value: 8.2, previous: 7.8), days: 30, previousSessions: 3)
            == "+0,4 par rapport aux 30 jours précédents")
        #expect(StatsText.rpeDelta(StatsComparison(value: 7, previous: 8.2), days: 365, previousSessions: 3)
            == "\u{2212}1,2 par rapport à l'année précédente")
        #expect(StatsText.rpeDelta(StatsComparison(value: 7, previous: nil), days: 30, previousSessions: 0)
            == "pas de période précédente")
        #expect(StatsText.rpeDeltaSpoken(StatsComparison(value: 8.2, previous: 7.8), days: 30, previousSessions: 3)
            == "plus 0,4 par rapport aux 30 jours précédents")
    }

    @Test func aPreviousPeriodWithoutARatedSetIsNamed() {
        // Des séances la période d'avant, mais aucune série notée : la période existe.
        let comparison = StatsComparison(value: 7, previous: nil)
        #expect(StatsText.rpeDelta(comparison, days: 30, previousSessions: 2)
            == "aucune série notée sur la période précédente")
        #expect(StatsText.rpeDeltaSpoken(comparison, days: 30, previousSessions: 2)
            == "aucune série notée sur la période précédente")
    }

    @Test func theGoalsRateIsRoundedDown() {
        // 249/250 n'est pas 100 % : seul un compte plein l'est.
        #expect(StatsText.goalsRate(GoalTally(reached: 249, total: 250)) == "99 %")
        #expect(StatsText.goalsRate(GoalTally(reached: 250, total: 250)) == "100 %")
        #expect(StatsText.goalsRate(GoalTally(reached: 29, total: 100)) == "29 %")
        #expect(StatsText.goalsRate(GoalTally(reached: 2, total: 3)) == "66 %")
        #expect(StatsText.goalsRate(GoalTally()) == nil)
    }

    @Test func minutesDeltaIsInMinutes() {
        #expect(StatsText.minutesDelta(StatsComparison(value: 62, previous: 58), days: 30)
            == "+4 min par rapport aux 30 jours précédents")
        #expect(StatsText.minutesDeltaSpoken(StatsComparison(value: 57, previous: 58), days: 7)
            == "moins 1 minute par rapport aux 7 jours précédents")
    }

    @Test func categoriesAreNamed() {
        #expect(RepZone.allCases.map(StatsText.repZoneTitle) == ["1 à 5 reps", "6 à 12 reps", "13 reps et plus"])
        #expect(StatsText.repZoneSpoken(.high) == "13 répétitions et plus")
        #expect([SetType.working, .warmup, .drop, .failure].map(StatsText.setTypeTitle)
            == ["Normales", "Échauffement", "Dégressives", "À l'échec"])
        #expect(StatsText.routineName(RoutineCount(name: "", sessions: 2)) == "Séance sans titre")
        #expect(StatsText.sessionsToGo(1) == "Encore 2 séances sur la période")
        #expect(StatsText.sessionsToGo(2) == "Encore 1 séance sur la période")
    }

    @Test func goalsDetailAgreesInNumber() {
        #expect(StatsText.goalsDetail(GoalTally(reached: 32, total: 40)) == "32/40 exercices")
        #expect(StatsText.goalsDetail(GoalTally(reached: 1, total: 1)) == "1/1 exercice")
        #expect(StatsText.goalsDetailSpoken(GoalTally(reached: 32, total: 40)) == "32 exercices sur 40")
    }
}

/// Les textes des records récents : jour, critère, valeur, gain et pastilles.
struct StatsRecentRecordsTextTests {
    private let calendar = Texts.calendar
    private let today = Texts.today

    @Test func dayHeadersCountBackSixDays() {
        #expect(StatsText.recentDayTitle(Texts.date(11, 20), calendar: calendar, today: today) == "Aujourd'hui · 20 nov.")
        #expect(StatsText.recentDayTitle(Texts.date(11, 19), calendar: calendar, today: today) == "Hier · 19 nov.")
        #expect(StatsText.recentDayTitle(Texts.date(11, 14), calendar: calendar, today: today) == "Il y a 6 j · 14 nov.")
        #expect(StatsText.recentDayTitle(Texts.date(11, 13), calendar: calendar, today: today) == "13 nov.")
        #expect(StatsText.recentDayTitle(Texts.date(12, 30, year: 2025), calendar: calendar, today: today) == "30 déc. 2025")
        #expect(StatsText.recentDaySpoken(Texts.date(11, 17), calendar: calendar, today: today) == "Il y a 3 jours, 17 novembre")
    }

    @Test func criteriaAreNamedWithTheirValue() {
        #expect(StatsText.criterionTitle(.maxWeight, loadKind: .external) == "Charge max")
        #expect(StatsText.criterionTitle(.estimatedOneRepMax, loadKind: .external) == "1RM estimé")
        #expect(StatsText.criterionTitle(.weightAtReps(5), loadKind: .external) == "Meilleure charge à 5 reps")
        #expect(StatsText.criterionTitle(.weightAtReps(1), loadKind: .external) == "Meilleure charge à 1 rep")
        #expect(StatsText.criterionTitle(.repsAtWeight(70), loadKind: .external) == "Reps à 70 kg")
        #expect(StatsText.criterionTitle(.repsAtWeight(10), loadKind: .bodyweight) == "Reps à +10 kg")
        #expect(StatsText.criterionTitle(.repsAtWeight(20), loadKind: .assisted) == "Reps à \u{2212}20 kg")
        #expect(StatsText.criterionTitle(.repsAtWeight(0), loadKind: .bodyweight) == "Reps au poids du corps")
        #expect(StatsText.criterionValue(Texts.beaten(.estimatedOneRepMax, 115.48)) == "115,5 kg")
        #expect(StatsText.criterionValue(Texts.beaten(.repsAtWeight(70), 12)) == "12 reps")
    }

    @Test func gainIsAgainstTheFormerBest() {
        #expect(StatsText.gainText(Texts.beaten(.maxWeight, 100, previous: 97.5)) == "+2,5 kg")
        #expect(StatsText.gainText(Texts.beaten(.repsAtWeight(70), 12, previous: 10)) == "+2 reps")
        #expect(StatsText.gainText(Texts.beaten(.weightAtReps(12), 60)) == nil)
    }

    @Test func pillsMergeTiersAndNameTheOthers() {
        #expect(StatsText.pillText(.tiers([1, 3, 5], weightKg: 65), loadKind: .external) == "à 1, 3 et 5 reps 65 kg")
        #expect(StatsText.pillText(.tiers([5], weightKg: 100), loadKind: .external) == "à 5 reps 100 kg")
        #expect(StatsText.pillText(.tiers([1], weightKg: 100), loadKind: .external) == "à 1 rep 100 kg")
        #expect(StatsText.pillText(.criterion(Texts.beaten(.estimatedOneRepMax, 115.5)), loadKind: .external)
            == "1RM estimé 115,5 kg")
        #expect(StatsText.pillText(.criterion(Texts.beaten(.repsAtWeight(70), 12)), loadKind: .external) == "12 reps à 70 kg")
        #expect(StatsText.pillText(.criterion(Texts.beaten(.repsAtWeight(0), 15)), loadKind: .bodyweight)
            == "15 reps au poids du corps")
    }

    @Test func aRecentRecordIsSpokenInWords() {
        let line = RecentRecordLine(
            exercise: .content(id: "bench-press-barbell"), name: "Développé couché", sessionID: UUID(), date: today,
            loadKind: .external, main: Texts.beaten(.maxWeight, 100, previous: 90),
            pills: [.criterion(Texts.beaten(.estimatedOneRepMax, 116.1)), .tiers([1, 3, 5], weightKg: 100)])
        #expect(StatsText.recentRecordSpoken(line) == """
            Développé couché : charge max 100 kilos, plus 10 kilos. Aussi : maximum estimé sur une répétition 116,1 kilos ; \
            à 1, 3 et 5 répétitions 100 kilos.
            """)
        let new = RecentRecordLine(exercise: .content(id: "pull-up"), name: "Tractions", sessionID: UUID(), date: today,
                                   loadKind: .bodyweight, main: Texts.beaten(.repsAtWeight(10), 8), pills: [])
        #expect(StatsText.recentRecordSpoken(new) == "Tractions : 8 répétitions avec un lest de 10 kilos, premier record.")
    }

    @Test func aCriterionWithoutAFormerBestIsAFirstNotANew() {
        // « nouveau », en pied de la vue Records, marque ce qui a été battu dans la période : la carte dit « premier ».
        #expect(StatsText.firstRecordMark == "premier")
    }
}
