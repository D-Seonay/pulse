import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing
@testable import TodayFeature

/// One line per adjustment, the buttons and the day with nothing to adjust of the « Pourquoi » screen.
struct WhyChangesTests {
    private typealias Change = WhyContent.Change

    private func pills(_ content: WhyContent) -> [String] {
        content.changes.map(\.pill)
    }

    // MARK: - Strength training

    @Test func fatigueChangesOnPush() throws {
        let content = try WhyFixture.content(WhyFixture.recovery())
        #expect(pills(content) == ["\u{2212}4", "7,5", "+45", "="])
        #expect(content.changes[0].title == "Volume réduit de 19 à 15 séries")
        let lost = try ["bench-press-barbell", "chest-press-machine", "pec-deck-machine", "crunch-machine"].map(WhyFixture.name)
        #expect(content.changes[0].detail == "Une série en moins sur : \(lost[0]), \(lost[1]), \(lost[2]) et \(lost[3]).")
        let bench = try WhyFixture.name("bench-press-barbell")
        #expect(content.changes[1] == Change(pill: "7,5", title: "Effort plafonné à RPE 7,5",
                                             detail: "Arrête-toi deux répétitions avant l'échec sur chaque série de travail."))
        #expect(content.changes[2].title == "Repos rallongés de 45 secondes")
        #expect(content.changes[2].detail == "2 min 45 au lieu de 2 min sur \(bench).")
        #expect(content.changes[3] == Change(pill: "=", title: "Charges inchangées",
                                             detail: "Celles de ta dernière séance, sans surcharge progressive aujourd'hui."))
    }

    @Test func restChangeIsSpokenInFull() throws {
        let content = try WhyFixture.content(WhyFixture.recovery())
        let bench = try WhyFixture.name("bench-press-barbell")
        #expect(content.changes[2].spokenDetail == "2 minutes 45 au lieu de 2 minutes sur \(bench).")
        #expect(content.changes[2].accessibilityLabel
            == "Repos rallongés de 45 secondes, 2 minutes 45 au lieu de 2 minutes sur \(bench).")
        // Without its own spoken detail, the row reads the written detail; without a detail, the title alone.
        #expect(content.changes[3].spokenDetail == nil)
        #expect(content.changes[3].accessibilityLabel
            == "Charges inchangées, Celles de ta dernière séance, sans surcharge progressive aujourd'hui.")
        #expect(Change(pill: "✓", title: "Rien à alléger aujourd'hui.", detail: nil).accessibilityLabel == "Rien à alléger aujourd'hui.")
    }

    @Test func spokenRestNeverAbbreviates() throws {
        for score in [75.0, 58.0] {
            let content = try WhyFixture.content(WhyFixture.recovery(score: score))
            for detail in content.changes.compactMap(\.spokenDetail) {
                for forbidden in [" min ", " s ", " s."] { #expect(!detail.contains(forbidden), "« \(detail) »") }
            }
        }
    }

    @Test func normalAddsRestAndKeepsTheLoads() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(score: 75))
        let bench = try WhyFixture.name("bench-press-barbell")
        #expect(pills(content) == ["+15", "="])
        #expect(content.changes[0].title == "Repos rallongés de 15 secondes")
        #expect(content.changes[0].detail == "2 min 15 au lieu de 2 min sur \(bench).")
    }

    // MARK: - Loads

    private let benchIncrease = SessionAdjustment(
        kind: .load, reason: "Développé couché : +2,5 kg sur 4 séries, 10 répétitions atteintes la dernière fois", value: 2.5)

    /// A normal day: the day's load increases take the place of « Charges inchangées ».
    @Test func normalDayWhyListsTheLoadIncreases() throws {
        let assisted = SessionAdjustment(kind: .load, reason: "Tractions assistées : assistance −5 kg sur 3 séries", value: -5)
        let content = try WhyFixture.content(WhyFixture.recovery(score: 75), loadAdjustments: [benchIncrease, assisted])
        #expect(pills(content) == ["+15", "+2,5", "\u{2212}5"])
        #expect(content.changes[1] == Change(pill: "+2,5", title: benchIncrease.reason, detail: nil))
        #expect(!content.changes.contains { $0.title == "Charges inchangées" })
    }

    @Test func optimalDayListsTheLoadIncreasesAfterTheNothingToLightenLine() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(score: 95), loadAdjustments: [benchIncrease])
        #expect(pills(content) == ["✓", "+2,5"])
    }

    @Test func normalDayWithoutIncreaseSaysWhy() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(score: 75), loadAdjustments: [])
        #expect(content.changes.last == Change(
            pill: "=", title: "Charges de la dernière fois : aucune série n'a atteint le haut de sa fourchette", detail: nil))
    }

    @Test func fatigueDayKeepsTheLoadsEvenWithIncreasesGiven() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(), loadAdjustments: [benchIncrease])
        #expect(content.changes.last?.title == "Charges inchangées")
        #expect(!pills(content).contains("+2,5"))
    }

    @Test func fatigueDaySaysTheDropsOfTheDay() throws {
        // A comeback lowers the bench press even on a fatigue day: the line says it, « Charges inchangées » would be wrong.
        let drop = SessionAdjustment(kind: .load, reason: "Développé couché — Reprise après 9 semaines : −10 %", value: -7.5)
        let content = try WhyFixture.content(WhyFixture.recovery(), loadAdjustments: [benchIncrease, drop])
        #expect(content.changes.last == Change(pill: "\u{2212}7,5", title: "Développé couché — Reprise après 9 semaines : −10 %",
                                               detail: nil))
        #expect(!content.changes.contains { $0.title == "Charges inchangées" })
        #expect(!pills(content).contains("+2,5"))
    }

    /// Without a load computation (estimated score, calibration in progress: the increase is blocked), the original line stays.
    @Test func normalDayWithoutLoadsKeepsTheUnchangedLine() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(score: 75))
        #expect(content.changes.last?.title == "Charges inchangées")
    }

    @Test func manyLostSetsOnOneExerciseSaySeveral() throws {
        let day = RoutineDay(order: 0, name: "Jambes", kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: .content(id: "bench-press-barbell"), sets: 8, repsMin: 6, repsMax: 10,
                            targetRPE: 7, restSeconds: 120)
        ])
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: .strength(day))
        let bench = try WhyFixture.name("bench-press-barbell")
        #expect(content.changes[0].detail == "Des séries en moins sur : \(bench).")
    }

    /// A user's exercise is named in the lost sets and the lengthened rests.
    @Test func customExercisesAreNamed() throws {
        let now = TodayClock.date("2026-11-02T08:00")
        let shrug = UserExercise(
            name: "Shrug (Haltère)", primaryMuscle: .traps, secondaryMuscles: [], equipment: .dumbbell, pattern: .shoulderIsolation,
            region: .upper, isUnilateral: false, defaultIncrementKg: 2.5, defaultRestSeconds: 60, createdAt: now, updatedAt: now)
        let day = RoutineDay(order: 0, name: "Épaules", kind: .strength, exercises: [
            RoutineExercise(order: 0, exercise: .user(id: shrug.id), sets: 8, repsMin: 10, repsMax: 12, targetRPE: 7, restSeconds: 60)
        ])
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: .strength(day), userExercises: [shrug])
        #expect(content.changes[0].detail == "Des séries en moins sur : Shrug (Haltère).")
        #expect(content.changes.first { $0.pill == "+45" }?.detail == "1 min 45 au lieu de 1 min sur Shrug (Haltère).")
    }

    @Test func optimalHasNothingToLighten() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(score: 95))
        #expect(content.changes == [Change(pill: "✓", title: "Rien à alléger aujourd'hui.", detail: nil)])
        #expect(content.restoreTitle == nil)
        #expect(content.primaryAction == .startSession)
    }

    @Test func overreachedStartsMobility() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(score: 30))
        #expect(content.changes == [Change(
            pill: "20", title: "Séance remplacée par 20 min de mobilité ou du repos, au choix",
            detail: "La séance prévue reste disponible avec « Rétablir la séance d'origine ».")])
        #expect(content.primaryAction == .startMobility)
        #expect(content.restoreTitle == "Rétablir la séance d'origine")
    }

    @Test func actionTitles() {
        #expect(WhyContent.Action.startSession.title == "Valider et démarrer")
        #expect(WhyContent.Action.startMobility.title == "Démarrer 20 min de mobilité")
    }

    // MARK: - Original session

    @Test func adjustedOffersToRestoreTheOriginal() throws {
        let content = try WhyFixture.content(WhyFixture.recovery())
        #expect(content.restoreTitle == "Rétablir la séance d'origine")
        #expect(content.primaryAction == .startSession)
    }

    @Test func restoredOffersBackToAdjusted() throws {
        let content = try WhyFixture.content(WhyFixture.recovery { $0.originalSessionChosen = true })
        #expect(content.restoreTitle == "Revenir à l'ajustée")
        #expect(pills(content) == ["\u{2212}4", "7,5", "+45", "="])
    }

    @Test func restoredOverreachedStartsTheSession() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(score: 30) { $0.originalSessionChosen = true })
        #expect(content.primaryAction == .startSession)
        #expect(content.restoreTitle == "Revenir à l'ajustée")
    }

    // MARK: - Run, rest, no program

    @Test func intervalsSwapForEasyOnFatigue() throws {
        let run = try WhyFixture.plannedDay("runner-strength", on: "2026-11-05T08:00")
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: run)
        #expect(content.changes == [Change(pill: "→", title: "Fractionné remplacé par une sortie facile", detail: nil)])
        #expect(content.primaryAction == nil)
        #expect(content.restoreTitle == "Rétablir la séance d'origine")
    }

    @Test func guidedIntervalsLoseRepetitionsOnFatigue() throws {
        guard case .run(var day) = try WhyFixture.plannedDay("runner-strength", on: "2026-11-05T08:00") else {
            Issue.record("Une course était attendue")
            return
        }
        day.runIntervals = IntervalWorkout(warmupMinutes: 10, repetitions: 8, effort: .meters(400), recoverySeconds: 90,
                                           cooldownMinutes: 10)
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: .run(day))
        #expect(content.changes == [Change(pill: "\u{2212}2", title: "Fractionné allégé : 6 répétitions au lieu de 8",
                                           detail: "Même échauffement, même effort, même récupération : seulement moins de répétitions.")])
    }

    @Test func singleGuidedRepetitionIsSwappedForAnEasyRunOfItsEstimatedDuration() throws {
        guard case .run(var day) = try WhyFixture.plannedDay("runner-strength", on: "2026-11-05T08:00") else {
            Issue.record("Une course était attendue")
            return
        }
        day.runTargetMinutes = nil
        day.runIntervals = IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .seconds(1_200), recoverySeconds: 0,
                                           cooldownMinutes: 10)
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: .run(day))
        #expect(content.changes == [Change(
            pill: "→", title: "Fractionné remplacé par une sortie facile de 40 min",
            detail: "Durée estimée : échauffement, efforts, récupérations et retour au calme, un effort en distance à 6 min/km.")])
    }

    @Test func longRunIsShortenedOnFatigue() throws {
        let day = RoutineDay(order: 3, name: "Sortie longue", kind: .run, runType: .long, runTargetMinutes: 60)
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: .run(day))
        #expect(content.changes == [Change(pill: "\u{2212}20 %", title: "Sortie longue raccourcie : 50 min au lieu de 60",
                                           detail: "Même allure facile, seulement moins longtemps : la fatigue ne s'accumule pas.")])
        #expect(content.restoreTitle == "Rétablir la séance d'origine")
    }

    // MARK: - Target pace

    private static let fiveK = RunPaceEffort(meters: 5_000, seconds: 1_470, date: TodayClock.date("2026-11-12T08:00"))

    @Test func paceTargetSaysWhereItComesFrom() throws {
        let day = RoutineDay(order: 1, name: "Sortie facile", kind: .run, runType: .easy, runTargetMinutes: 40)
        let target = try #require(RunPaceTarget.make(runType: .easy, intervals: nil, source: Self.fiveK, eased: false))
        let content = try WhyFixture.content(WhyFixture.recovery(score: 95), plannedDay: .run(day), runPace: target)
        #expect(content.changes == [
            Change(pill: "✓", title: "Rien à alléger aujourd'hui.", detail: nil),
            Change(pill: "\u{2248}", title: "Allure cible 5:55\u{2013}6:25 /km", detail: "D'après ton 5 km en 24:30 du 12 nov.",
                   spokenDetail: "D'après ton 5 km en 24 minutes 30 du 12 novembre.",
                   spokenTitle: "Allure cible : 5 minutes 55 à 6 minutes 25 par kilomètre")
        ])
        // Once the session is done, the target is no longer said.
        let done = try WhyFixture.content(WhyFixture.recovery(score: 95), plannedDay: .run(day), runPace: target, progress: .done)
        #expect(done.changes.count == 1)
    }

    @Test func easedPaceTargetSaysTheFatigueShift() throws {
        let day = RoutineDay(order: 3, name: "Sortie longue", kind: .run, runType: .long, runTargetMinutes: 60)
        let target = try #require(RunPaceTarget.make(runType: .long, intervals: nil, source: Self.fiveK, eased: true))
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: .run(day), runPace: target)
        let pace = try #require(content.changes.last)
        #expect(pace.title == "Allure cible 6:05\u{2013}6:35 /km")
        #expect(pace.detail == "D'après ton 5 km en 24:30 du 12 nov. Fatigue modérée : 10 s/km plus lente que d'habitude.")
        #expect(content.changes.first?.title == "Sortie longue raccourcie : 50 min au lieu de 60")
    }

    @Test func paceSourcesNameTheirDistance() {
        let date = TodayClock.date("2026-12-03T08:00")
        let source = { (meters: Double, seconds: Double) in
            WhyRunPace.source(RunPaceEffort(meters: meters, seconds: seconds, date: date), calendar: TodayClock.calendar, spoken: false)
        }
        #expect(source(10_000, 3_050) == "D'après ton 10 km en 50:50 du 3 déc.")
        #expect(source(21_097.5, 6_725) == "D'après ton semi-marathon en 1:52:05 du 3 déc.")
        #expect(source(7_240, 2_470) == "D'après ta sortie de 7,2 km en 41:10 du 3 déc.")
        let english = AppLanguage.inEnglish {
            PulseUnits.$scoped.withValue(PulseUnits(measurementSystem: .metric, locale: AppLanguage.english)) {
                (source(5_000, 1_470), source(7_240, 2_470))
            }
        }
        #expect(english.0 == "Based on your 5K in 24:30 on Dec 3.")
        #expect(english.1 == "Based on your 7.2 km run in 41:10 on Dec 3.")
    }

    @Test func overreachedRunSuggestsRest() throws {
        let run = try WhyFixture.plannedDay("runner-strength", on: "2026-11-05T08:00")
        let content = try WhyFixture.content(WhyFixture.recovery(score: 30), plannedDay: run)
        #expect(content.changes == [Change(pill: "0", title: "Repos conseillé plutôt que la course", detail: nil)])
        #expect(content.primaryAction == nil)
    }

    @Test func optimalRunHasNothingToLighten() throws {
        let run = try WhyFixture.plannedDay("runner-strength", on: "2026-11-05T08:00")
        let content = try WhyFixture.content(WhyFixture.recovery(score: 95), plannedDay: run)
        #expect(content.changes == [Change(pill: "✓", title: "Rien à alléger aujourd'hui.", detail: nil)])
    }

    @Test func restDayHasNothingToAdjust() throws {
        let rest = try WhyFixture.plannedDay("ppl-3", on: "2026-11-03T08:00")
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: rest)
        #expect(content.changes == [Change(pill: "✓", title: "Pas de séance aujourd'hui : rien à ajuster.", detail: nil)])
        #expect(content.primaryAction == nil)
        #expect(content.restoreTitle == nil)
    }

    @Test func noProgramHasNothingToAdjust() throws {
        let content = try WhyFixture.content(WhyFixture.recovery(), plannedDay: .noProgram)
        #expect(content.changes == [Change(pill: "✓", title: "Pas de séance aujourd'hui : rien à ajuster.", detail: nil)])
        #expect(content.primaryAction == nil)
    }
}
