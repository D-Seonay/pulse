import Foundation
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import Testing

struct SessionLaunchTests {
    private typealias Fix = LiveFixtures
    private let day = Fix.day([Fix.exercise(Fix.bench, order: 0, rpe: 8, rest: 120), Fix.exercise(Fix.pecDeck, order: 1, rpe: 8, rest: 60)])

    @Test func anAdjustedDayStartsAdjustedWithItsAdjustmentsApplied() {
        let launch = Fix.launch(day, .moderateFatigue)
        #expect(launch.title == "Push" && launch.day?.exercises[0].sets == 2 && launch.day?.exercises[0].restSeconds == 165)
        #expect(launch.applied.map(\.kind) == [.volume, .rpeCap, .rest] && launch.refused.isEmpty)
        #expect(!launch.policy.allowsIncrease)
    }

    @Test func theOriginalSessionRefusesTheCategoryAdjustments() {
        let launch = Fix.launch(day, .moderateFatigue, originalChosen: true)
        #expect(launch.day == day)
        #expect(launch.applied.isEmpty && launch.refused.map(\.kind) == [.volume, .rpeCap, .rest])
        #expect(!launch.policy.allowsIncrease)
    }

    @Test func aNormalOriginalSessionStillAllowsIncreases() {
        let launch = Fix.launch(day, .normal, originalChosen: true)
        #expect(launch.day == day && launch.applied.isEmpty && launch.refused.map(\.kind) == [.rest])
        #expect(launch.policy.allowsIncrease)
    }

    @Test func overreachedAlwaysStartsTheOriginalWithoutIncrease() {
        for chosen in [false, true] {
            let launch = Fix.launch(day, .overreached, originalChosen: chosen)
            #expect(launch.day == day && launch.applied.isEmpty && launch.refused.map(\.kind) == [.replaceWithMobility])
            #expect(!launch.policy.allowsIncrease)
        }
    }

    @Test func noScoreOrAdaptationOffKeepsTheDayAsPlanned() {
        let none = Fix.launch(day, nil)
        #expect(none.day == day && none.applied.isEmpty && none.refused.isEmpty && none.policy.allowsIncrease)
        var profile = UserProfile(createdAt: .t0, updatedAt: .t0)
        profile.adaptationEnabled = false
        let off = SessionLaunch.routine(day, programID: nil, recovery: Fix.recovery(.moderateFatigue), originalChosen: false,
                                        profile: profile)
        #expect(off.day == day && off.applied.isEmpty && off.refused.isEmpty && off.policy.allowsIncrease)
    }

    /// An estimated score sets the session and the increase like a measured score (issue #201): its category decides, except for acute
    /// or marked pain at check-in, which blocks the increase even on a normal day.
    @Test func anEstimatedScoreAdjustsAndFollowsItsCategoryForIncreases() {
        func launch(_ category: RecoveryCategory, pain: Int?) -> SessionLaunch {
            let checkIn = pain.map {
                CheckIn(day: .t0, answers: CheckInAnswers(sleep: 4, pain: $0, motivation: 4), score: 75, createdAt: .t0, updatedAt: .t0)
            }
            return SessionLaunch.routine(day, programID: nil, recovery: Fix.recovery(category, estimated: true),
                                         originalChosen: false, profile: nil, checkIn: checkIn)
        }
        let normal = launch(.normal, pain: 2)
        #expect(normal.applied.map(\.kind) == [.rest] && normal.policy.allowsIncrease)
        #expect(!launch(.moderateFatigue, pain: 4).policy.allowsIncrease)
        #expect(!launch(.normal, pain: 1).policy.allowsIncrease)
        #expect(!launch(.normal, pain: 0).policy.allowsIncrease)
        #expect(!launch(.normal, pain: nil).policy.allowsIncrease)
    }

    @Test func aFreeSessionHasNoDay() {
        let launch = SessionLaunch.free(policy: ProgressionPolicy(allowsIncrease: false))
        #expect(launch.title == "Séance libre" && launch.day == nil && launch.programID == nil)
        #expect(launch.applied.isEmpty && launch.refused.isEmpty && !launch.policy.allowsIncrease)
    }

    @Test func theProgramIsKept() {
        let programID = UUID()
        let launch = SessionLaunch.routine(day, programID: programID, recovery: nil, originalChosen: false, profile: nil)
        #expect(launch.programID == programID)
    }

    @Test func aMixedDayLaunchCarriesNoDeloadNorFineTuning() {
        var mixed = day
        mixed.mixedCircuit = MixedCircuit(rounds: 1, steps: [MixedStep(exerciseID: MixedCircuit.runExerciseID, target: .meters(1000)),
                                              MixedStep(exerciseID: "sled-push", target: .meters(50))])
        let deload = DeloadStatus.active(since: .distantPast, until: .distantFuture)
        for status in [deload, .declined(until: .distantFuture), .none] {
            let unscored = SessionLaunch.routine(mixed, programID: nil, recovery: nil, originalChosen: false, profile: nil, deload: status)
            #expect(unscored.day == mixed && unscored.applied.isEmpty && unscored.refused.isEmpty && unscored.policy.allowsIncrease)
            #expect(unscored.loadFactor == 1 && unscored.historyLimit == nil)
            let launch = SessionLaunch.routine(mixed, programID: nil, recovery: Fix.recovery(.moderateFatigue), originalChosen: false,
                                               profile: UserProfile(createdAt: .t0, updatedAt: .t0), deload: status)
            #expect(launch.day == mixed && launch.applied.isEmpty && launch.refused.isEmpty)
            #expect(launch.loadFactor == 1 && launch.policy.allowsIncrease == false && launch.historyLimit == nil)
        }
    }
}
