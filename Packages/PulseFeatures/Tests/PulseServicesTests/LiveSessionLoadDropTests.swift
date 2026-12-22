import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// La baisse des charges après une pause ou deux séances sous la fourchette (`LoadDropRule`), « Remettre », et la note de la
/// dernière fois reprise sur la carte.
struct LiveSessionLoadDropTests {
    private typealias Fix = LiveFixtures
    private let flat = [Fix.done(Fix.bench, 100, 10), Fix.done(Fix.bench, 100, 10), Fix.done(Fix.bench, 100, 10)]

    /// Trois séries de bench à 100 kg, `reps` faites sur `planned` proposées.
    private func bench(_ reps: [Int], planned: Int = 8, weightKg: Double = 100) -> [WorkoutSet] {
        reps.map { Fix.done(Fix.bench, weightKg, $0, planned: planned) }
    }

    private func recent(_ daysAgo: Int, sets: [WorkoutSet]? = nil, note: String? = nil,
                        deloaded: Bool = false) -> RecentExerciseSession {
        RecentExerciseSession(startedAt: Date.t0.addingTimeInterval(-Double(daysAgo) * 86_400), isDeloaded: deloaded,
                              sets: sets ?? flat, note: note)
    }

    private func benchSession(history: [WorkoutSet]? = nil, recent: [RecentExerciseSession], warmups: Bool = false,
                              deload: DeloadStatus = .none, plateau: Bool = false) -> LiveSession {
        let launch = SessionLaunch.routine(Fix.day([Fix.exercise(Fix.bench)]), programID: nil, recovery: nil, originalChosen: false,
                                           profile: Fix.profile(), deload: deload)
        return Fix.session(launch, history: [Fix.bench: history ?? flat], warmups: warmups, recent: [Fix.bench: recent],
                           plateaus: plateau ? [Fix.bench] : [])
    }

    @Test func aLayoffLowersTheLoadsToTheBottomOfTheRangeAndSaysWhy() throws {
        let bench = benchSession(recent: [recent(100)]).exercises[0]
        #expect(bench.sets.map(\.proposed.weightKg) == [85, 85, 85])
        #expect(bench.sets.map(\.proposed.reps) == [8, 8, 8])
        #expect(bench.sets.map(\.weightKg) == [85, 85, 85])
        let drop = try #require(bench.loadDrop)
        #expect(drop.text == "Reprise après 14 semaines : −15 %")
        #expect(drop.originalWeightKg == 100 && drop.originalSets.map(\.reps) == [11, 11, 11])
        #expect(bench.dayNote == nil)
    }

    @Test func thePauseIsCountedInCalendarDaysLikeThePlateau() {
        // Lundi 19 h, puis 29 jours plus tard à 18 h 30 : plus de quatre semaines de calendrier, une reprise, comme pour le
        // plateau ; la veille, non.
        let last = RecentExerciseSession(startedAt: TestClock.date("2026-10-05T19:00"), sets: flat)
        let launch = Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil)
        func drop(on day: String) -> String? {
            LiveSessionPlanner.session(for: launch, directory: Fix.directory, history: [Fix.bench: flat], settings: [:],
                                       profile: Fix.profile(), now: TestClock.date(day), recent: [Fix.bench: [last]],
                                       calendar: TestClock.calendar).exercises[0].loadDrop?.text
        }
        #expect(drop(on: "2026-11-03T18:30") == "Reprise après plus de 4 semaines : −5 %")
        #expect(drop(on: "2026-11-02T18:30") == nil)
    }

    @Test func aShortBreakNoLongerLowersTheLoads() {
        // Trois semaines sans l'exercice : la force se garde, la progression reprend où elle était.
        let bench = benchSession(recent: [recent(21)]).exercises[0]
        #expect(bench.loadDrop == nil)
        #expect(bench.sets.map(\.proposed.weightKg) == [100, 100, 100])
    }

    // MARK: - Plateau

    @Test func aPlateauLowersTheLoadsByTenPercentAndSaysWhy() throws {
        let bench = benchSession(recent: [recent(3)], plateau: true).exercises[0]
        #expect(bench.sets.map(\.proposed.weightKg) == [90, 90, 90])
        #expect(bench.sets.map(\.proposed.reps) == [8, 8, 8])
        let drop = try #require(bench.loadDrop)
        #expect(drop.text == "Plateau : on repart un peu plus léger, −10 %")
        #expect(drop.originalWeightKg == 100)
    }

    @Test func aLayoffWinsOverAPlateau() {
        let bench = benchSession(recent: [recent(100)], plateau: true).exercises[0]
        #expect(bench.loadDrop?.text == "Reprise après 14 semaines : −15 %")
    }

    @Test func anAddedExerciseInAPlateauGetsTheDropToo() {
        let added = LiveSessionPlanner.exercise(Fix.bench, directory: Fix.directory, history: flat, settings: nil,
                                                profile: Fix.profile(), policy: ProgressionPolicy(allowsIncrease: true),
                                                recent: [recent(3)], now: .t0, plateau: true)
        #expect(added.loadDrop?.text == "Plateau : on repart un peu plus léger, −10 %")
    }

    // MARK: - Illness comeback

    /// Bench last done 12 days ago, then ill from 10 to 2 days ago: today's bench is the first one back.
    private func illProfile(reason: TrainingBreakReason = .illness) -> UserProfile {
        var profile = Fix.profile()
        let calendar = Calendar.current
        let first = calendar.startOfDay(for: Date.t0.addingTimeInterval(-10 * 86_400))
        let last = calendar.startOfDay(for: Date.t0.addingTimeInterval(-2 * 86_400))
        profile.trainingBreaks = [TrainingBreak(reason: reason, firstDay: first, lastDay: last, createdAt: .t0)]
        return profile
    }

    private func benchAfterBreak(_ profile: UserProfile, past: Bool = false) -> LiveExercise {
        var launch = SessionLaunch.routine(Fix.day([Fix.exercise(Fix.bench)]), programID: nil, recovery: nil, originalChosen: false,
                                           profile: profile)
        if past { launch.past = DateInterval(start: .t0.addingTimeInterval(-3600), duration: 3000) }
        return LiveSessionPlanner.session(for: launch, directory: Fix.directory, history: [Fix.bench: flat], settings: [:],
                                          profile: profile, now: .t0, recent: [Fix.bench: [recent(12)]]).exercises[0]
    }

    @Test func anExerciseBackAfterAnIllnessBreakDropsTenPercent() throws {
        let bench = benchAfterBreak(illProfile())
        #expect(bench.sets.map(\.proposed.weightKg) == [90, 90, 90])
        let drop = try #require(bench.loadDrop)
        #expect(drop.text == "Reprise après ta pause maladie : −10 %")
        #expect(drop.originalWeightKg == 100)
        #expect(benchAfterBreak(illProfile(reason: .vacation)).loadDrop == nil, "Only an illness break lightens the comeback")
        #expect(benchAfterBreak(illProfile(), past: true).loadDrop == nil, "A session logged afterwards already took place")
    }

    @Test func anAddedExerciseBackAfterAnIllnessBreakGetsTheDropToo() {
        let added = LiveSessionPlanner.exercise(Fix.bench, directory: Fix.directory, history: flat, settings: nil,
                                                profile: Fix.profile(), policy: ProgressionPolicy(allowsIncrease: true),
                                                recent: [recent(12)], now: .t0, illnessReturn: true)
        #expect(added.loadDrop?.text == "Reprise après ta pause maladie : −10 %")
    }

    // MARK: - Effort ressenti

    @Test func aMaximumAtRPETenIsConfirmedAgainstTheSessionBefore() {
        // La dernière fois, 100 × 12 à RPE 10 ; la fois d'avant, 100 × 10 : on garde 100 kg pour confirmer.
        let hard = [Fix.done(Fix.bench, 100, 12), Fix.done(Fix.bench, 100, 12), rpe(Fix.done(Fix.bench, 100, 12), 10)]
        let before = bench([10, 10, 10], planned: 10)
        let confirming = benchSession(history: hard, recent: [recent(3, sets: hard), recent(6, sets: before)]).exercises[0]
        #expect(confirming.sets.map(\.proposed.weightKg) == [100, 100, 100])
        #expect(confirming.dayNote?.contains("même charge pour confirmer") == true)
        // La fois d'avant déjà à 100 × 12 : la charge monte.
        let topped = bench([12, 12, 12], planned: 12)
        let confirmed = benchSession(history: hard, recent: [recent(3, sets: hard), recent(6, sets: topped)]).exercises[0]
        #expect(confirmed.sets.map(\.proposed.weightKg) == [102.5, 102.5, 102.5])
    }

    private func rpe(_ set: WorkoutSet, _ value: Double) -> WorkoutSet {
        var set = set
        set.rpe = value
        return set
    }

    @Test func aLayoffReplacesTheIncrease() {
        let topped = [Fix.done(Fix.bench, 100, 12), Fix.done(Fix.bench, 100, 12), Fix.done(Fix.bench, 100, 12)]
        let session = benchSession(history: topped, recent: [recent(120, sets: topped)])
        let bench = session.exercises[0]
        #expect(bench.sets.map(\.proposed.weightKg) == [80, 80, 80])
        #expect(bench.sets.allSatisfy { !$0.proposed.isIncrease })
        // « Remettre » reprend la charge de la dernière fois (100 kg), pas la hausse qu'elle aurait valu (102,5 kg).
        #expect(bench.loadDrop?.originalSets.map(\.weightKg) == [100, 100, 100])
        #expect(bench.loadDrop?.originalWeightKg == 100)
        #expect(!session.appliedAdjustments.contains { $0.kind == .load })
        #expect(bench.dayNote == nil)
    }

    @Test func twoMissedSessionsLowerOnlyThatExercise() throws {
        let missed = bench([7, 8, 8])
        let pecSets = [Fix.done(Fix.pecDeck, 50, 10), Fix.done(Fix.pecDeck, 50, 10)]
        let day = Fix.day([Fix.exercise(Fix.bench, order: 0), Fix.exercise(Fix.pecDeck, order: 1)])
        let session = Fix.session(Fix.launch(day, nil), history: [Fix.bench: missed, Fix.pecDeck: pecSets],
                                  recent: [Fix.bench: [recent(3, sets: missed), recent(6, sets: missed)],
                                           Fix.pecDeck: [recent(3, sets: pecSets), recent(6, sets: pecSets)]])
        let bench = session.exercises[0]
        #expect(bench.sets.map(\.proposed.weightKg) == [95, 95, 95])
        #expect(try #require(bench.loadDrop).text == "Deux séances sous la fourchette : −5 %")
        #expect(session.exercises[1].loadDrop == nil)
        #expect(session.exercises[1].sets.map(\.proposed.weightKg) == [50, 50, 50])
    }

    @Test func anExerciseAddedWithTheDefaultRangeIsJudgedOnItsOwnPastTargets() {
        // Un bench fait en 5 × 5, ajouté en séance : la fourchette par défaut (8–12) ne transforme pas 5 sur 5 en échecs.
        let fives = bench([5, 5, 5], planned: 5)
        let added = LiveSessionPlanner.exercise(Fix.bench, directory: Fix.directory, history: fives, settings: nil,
                                                profile: Fix.profile(), policy: ProgressionPolicy(allowsIncrease: true),
                                                recent: [recent(3, sets: fives), recent(6, sets: fives)], now: .t0)
        #expect(added.loadDrop == nil)
    }

    @Test func aDeloadedSessionBetweenTwoMissesIsSkippedButStillEndsTheLayoff() {
        let missed = bench([6, 6, 6])
        let bench = benchSession(history: missed, recent: [recent(2, deloaded: true), recent(20, sets: missed),
                                                           recent(23, sets: missed)]).exercises[0]
        #expect(bench.loadDrop?.text == "Deux séances sous la fourchette : −10 %")
    }

    @Test func aDeloadWeekThatAlreadyLowersMoreKeepsTheDeloadOnly() {
        let missed = bench([7, 8, 8])
        let bench = benchSession(history: missed, recent: [recent(3, sets: missed), recent(6, sets: missed)],
                                 deload: .active(since: .distantPast, until: .distantFuture)).exercises[0]
        #expect(bench.loadDrop == nil)
        #expect(bench.sets.first?.proposed.weightKg == 90)
    }

    @Test func duringADeloadWeekRestoringGivesLastTimesLoadsDeloaded() {
        // Une reprise après dix-sept semaines (−20 %) baisse plus que la décharge (−10 %, deux séries) : « Remettre » rend la charge
        // de la dernière fois décharge comprise, 100 × 0,9, pas la hausse déchargée (102,5 × 0,9 ≈ 92,5).
        let topped = bench([12, 12, 12], planned: 10)
        let bench = benchSession(history: topped, recent: [recent(120, sets: topped)],
                                 deload: .active(since: .distantPast, until: .distantFuture)).exercises[0]
        #expect(bench.sets.map(\.proposed.weightKg) == [80, 80])
        #expect(bench.loadDrop?.originalSets.map(\.weightKg) == [90, 90])
    }

    @Test func restoringPutsTheOldLoadsBackOnTheSetsStillToDo() throws {
        var session = benchSession(recent: [recent(100)])
        let bench = session.exercises[0]
        session.applyStructure(.validate(exercise: bench.id, set: bench.sets[0].id), now: .t0)
        session.applyStructure(.edit(exercise: bench.id, set: bench.sets[2].id, weightKg: 90), now: .t0)
        session.applyStructure(.restoreLoads(exercise: bench.id), now: .t0)
        let restored = session.exercises[0]
        #expect(restored.sets.map(\.weightKg) == [85, 100, 90])
        #expect(restored.sets.map(\.reps) == [8, 11, 8])
        #expect(restored.sets[1].proposed == ProposedSet(weightKg: 100, reps: 11) && !restored.sets[1].isEdited)
        #expect(restored.loadDrop == nil)
        let again = session
        session.applyStructure(.restoreLoads(exercise: bench.id), now: .t0)
        #expect(session == again)
    }

    @Test func restoringMatchesEachSetByIdentityAfterADeletion() {
        // 100, 95 puis 90 kg la dernière fois ; la première série supprimée avant « Remettre » : les deux autres reprennent 95
        // et 90 kg, pas 100 et 95.
        let ramp = [Fix.done(Fix.bench, 100, 10), Fix.done(Fix.bench, 95, 10), Fix.done(Fix.bench, 90, 10)]
        var session = benchSession(history: ramp, recent: [recent(36, sets: ramp)])
        let bench = session.exercises[0]
        session.applyStructure(.deleteSet(exercise: bench.id, set: bench.sets[0].id), now: .t0)
        session.applyStructure(.restoreLoads(exercise: bench.id), now: .t0)
        #expect(session.exercises[0].sets.map(\.weightKg) == [95, 90])
    }

    @Test func restoringAHigherLoadAddsBackTheWarmupsItNeeds() {
        // 40 kg la dernière fois, −20 % après dix-sept semaines : 32,5 kg s'échauffe en deux séries, 40 kg en trois.
        let light = [Fix.done(Fix.bench, 40, 10), Fix.done(Fix.bench, 40, 10), Fix.done(Fix.bench, 40, 10)]
        var session = benchSession(history: light, recent: [recent(120, sets: light)], warmups: true)
        let bench = session.exercises[0]
        let lowWarmups = bench.sets.filter { $0.setType == .warmup }.map(\.weightKg)
        session.applyStructure(.restoreLoads(exercise: bench.id), now: .t0)
        let plain = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil), history: [Fix.bench: light], warmups: true)
        let expected = plain.exercises[0].sets.filter { $0.setType == .warmup }.map(\.weightKg)
        #expect(expected.count > lowWarmups.count)
        #expect(session.exercises[0].sets.filter { $0.setType == .warmup }.map(\.weightKg) == expected)
    }

    @Test func restoringRecomputesTheWarmups() throws {
        var session = benchSession(recent: [recent(100)], warmups: true)
        let bench = session.exercises[0]
        let lowWarmups = bench.sets.filter { $0.setType == .warmup }.map(\.weightKg)
        #expect(!lowWarmups.isEmpty)
        session.applyStructure(.restoreLoads(exercise: bench.id), now: .t0)
        let plain = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench)]), nil), history: [Fix.bench: flat], warmups: true)
        let expected = plain.exercises[0].sets.filter { $0.setType == .warmup }.map(\.weightKg)
        #expect(session.exercises[0].sets.filter { $0.setType == .warmup }.map(\.weightKg) == expected)
        #expect(expected != lowWarmups)
    }

    @Test func theNoteOfLastTimeIsPinnedToTheCard() {
        #expect(benchSession(recent: [recent(3, note: "Banc cran 3"), recent(6, note: "Ancienne")]).exercises[0].note
                == "Banc cran 3")
        #expect(benchSession(recent: [recent(3), recent(6, note: "Ancienne")]).exercises[0].note == nil)
        #expect(benchSession(recent: []).exercises[0].note == nil)
    }

    @Test func anAddedExerciseGetsTheDropAndTheNoteToo() {
        let added = LiveSessionPlanner.exercise(Fix.bench, directory: Fix.directory, history: flat, settings: nil,
                                                profile: Fix.profile(), policy: ProgressionPolicy(allowsIncrease: true),
                                                recent: [recent(100, note: "Prise serrée")], now: .t0)
        #expect(added.loadDrop?.text == "Reprise après 14 semaines : −15 %")
        #expect(added.note == "Prise serrée")
    }
}
