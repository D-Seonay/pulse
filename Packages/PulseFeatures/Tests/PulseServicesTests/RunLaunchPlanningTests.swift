import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

struct RunLaunchPlanningTests {
    private let programID = UUID()

    private func day(_ type: RunType, minutes: Int? = nil, km: Double? = nil) -> RoutineDay {
        RoutineDay(order: 2, name: "Course du jeudi", kind: .run, runType: type, runTargetMinutes: minutes, runTargetKm: km)
    }

    @Test func plannedRunKeepsTypeTargetAndOrigin() {
        let planned = day(.long, km: 12)
        let launch = RunLaunch.planned(planned, programID: programID, adjusted: nil)
        #expect(launch.title == "Sortie longue")
        #expect(launch.runType == .long)
        #expect(launch.targetKm == 12)
        #expect(launch.targetMinutes == nil)
        #expect(launch.programID == programID)
        #expect(launch.routineDayID == planned.id)
        #expect(launch.adjustmentNote == nil)
    }

    @Test func untypedDayIsTitledByItsName() {
        let planned = RoutineDay(order: 0, name: "Footing du matin", kind: .run, runTargetMinutes: 30)
        #expect(RunLaunch.planned(planned, programID: nil, adjusted: nil).title == "Footing du matin")
    }

    @Test func swappedIntervalsBecomeEasy() {
        let planned = day(.intervals, minutes: 40)
        let adjusted = AdjustedSession(day: planned, adjustments: [SessionAdjustment(kind: .swapIntervalsForEasy, reason: "Fatigue")])
        let launch = RunLaunch.planned(planned, programID: programID, adjusted: adjusted)
        #expect(launch.runType == .easy)
        #expect(launch.title == "Sortie facile")
        #expect(launch.adjustmentNote == "au lieu du fractionné")
        #expect(launch.targetMinutes == 40)
        #expect(launch.routineDayID == planned.id)
    }

    /// Un fractionné guidé n'a pas d'objectif : échangé contre une sortie facile, il part avec sa durée estimée (10 min, 1 km à
    /// 6 min/km, 10 min : 26 min).
    @Test func swappedGuidedIntervalsRunTheirEstimatedDuration() {
        let planned = RoutineDay(order: 2, name: "Fractionné", kind: .run, runType: .intervals,
                                 runIntervals: IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .meters(1_000),
                                                               recoverySeconds: 0, cooldownMinutes: 10))
        let adjusted = SessionAdjuster.adjust(planned, category: .moderateFatigue)
        let launch = RunLaunch.planned(planned, programID: programID, adjusted: adjusted)
        #expect(launch.runType == .easy && launch.intervals == nil && launch.adjustmentNote == "au lieu du fractionné")
        #expect(launch.targetMinutes == 26 && launch.targetKm == nil)
    }

    @Test func suggestRestKeepsTheTarget() {
        let planned = day(.intervals, minutes: 35)
        let adjusted = AdjustedSession(day: planned, adjustments: [SessionAdjustment(kind: .suggestRest, reason: "Surmenage")])
        let launch = RunLaunch.planned(planned, programID: programID, adjusted: adjusted)
        #expect(launch.runType == .intervals)
        #expect(launch.title == "Fractionné")
        #expect(launch.targetMinutes == 35)
        #expect(launch.adjustmentNote == "repos conseillé aujourd'hui")
    }

    @Test func adjustmentWithoutRunChangeAddsNoNote() {
        let planned = day(.easy, minutes: 30)
        let launch = RunLaunch.planned(planned, programID: programID, adjusted: AdjustedSession(day: planned))
        #expect(launch.runType == .easy)
        #expect(launch.adjustmentNote == nil)
    }

    @Test func shorterLongRunLeavesWithItsShortenedTargets() {
        let planned = day(.long, minutes: 75, km: 15)
        let adjusted = SessionAdjuster.adjust(planned, category: .moderateFatigue)
        let launch = RunLaunch.planned(planned, programID: programID, adjusted: adjusted)
        #expect(launch.runType == .long)
        #expect(launch.targetMinutes == 60 && launch.targetKm == 12)
        #expect(launch.adjustmentNote == "raccourcie de 20 %, fatigue modérée")
        // « Séance d'origine » : la sortie part telle que prévue.
        let original = RunLaunch.planned(planned, programID: programID, adjusted: nil)
        #expect(original.targetMinutes == 75 && original.targetKm == 15 && original.adjustmentNote == nil)
    }

    /// Un 5 km en 25:00 : allure 5 km de 5:00/km.
    private let fiveK = RunPaceEffort(meters: 5_000, seconds: 1_500, date: Date(timeIntervalSince1970: 1_790_000_000))

    @Test func plannedRunCarriesItsPaceTarget() throws {
        let easy = RunLaunch.planned(day(.easy, minutes: 40), programID: programID, adjusted: nil, paceSource: fiveK)
        let target = try #require(easy.paceTarget)
        #expect(target.kind == .steady && target.range == RunPaceRange(fastest: 360, slowest: 390) && target.source == fiveK)
        let eased = RunLaunch.planned(day(.long, minutes: 60), programID: programID, adjusted: nil, paceSource: fiveK, easesPace: true)
        #expect(eased.paceTarget?.range == RunPaceRange(fastest: 370, slowest: 400))
        #expect(RunLaunch.planned(day(.easy, minutes: 40), programID: programID, adjusted: nil).paceTarget == nil)
    }

    @Test func paceTargetFollowsTheRunAsItLeaves() throws {
        let guided = RoutineDay(order: 2, name: "Fractionné", kind: .run, runType: .intervals, runIntervals: .standard)
        let intervals = RunLaunch.planned(guided, programID: programID, adjusted: nil, paceSource: fiveK)
        #expect(intervals.paceTarget?.kind == .effort)
        #expect(intervals.paceTarget?.range == RunPaceRange(fastest: 295, slowest: 305))
        // Échangé contre une sortie facile en fatigue modérée : la cible devient celle d'une sortie facile, glissée de 10 s/km.
        let single = RoutineDay(order: 2, name: "Fractionné", kind: .run, runType: .intervals,
                                runIntervals: IntervalWorkout(warmupMinutes: 10, repetitions: 1, effort: .meters(1_000),
                                                              recoverySeconds: 0, cooldownMinutes: 10))
        let swapped = RunLaunch.planned(single, programID: programID,
                                        adjusted: SessionAdjuster.adjust(single, category: .moderateFatigue),
                                        paceSource: fiveK, easesPace: true)
        let target = try #require(swapped.paceTarget)
        #expect(swapped.runType == .easy && target.kind == .steady && target.isEased)
        #expect(target.range == RunPaceRange(fastest: 370, slowest: 400))
        // Un fractionné non guidé ne dit pas la longueur de ses efforts : pas de cible.
        #expect(RunLaunch.planned(day(.intervals, minutes: 40), programID: programID, adjusted: nil, paceSource: fiveK)
            .paceTarget == nil)
    }

    @Test func freeRunHasNoTarget() {
        let launch = RunLaunch.free()
        #expect(launch.title == "Course libre")
        #expect(launch.runType == nil)
        #expect(launch.targetMinutes == nil)
        #expect(launch.targetKm == nil)
        #expect(launch.programID == nil)
        #expect(launch.routineDayID == nil)
        #expect(launch.targetProgress(movingSeconds: 600, distanceMeters: 2_000) == nil)
        #expect(launch.paceTarget == nil)
    }
}
