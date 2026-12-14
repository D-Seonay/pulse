import Foundation
import PulseDomain
import PulseRecoveryEngine
@testable import PulseServices
import Testing

/// Remplacer un exercice en séance (spec M4 §8.3, §19.3).
struct ReplacementTests {
    private typealias Fix = LiveFixtures
    private let dumbbellBench = ExerciseReference.content(id: "bench-press-dumbbell")
    private let chestPress = ExerciseReference.content(id: "chest-press-machine")
    private let inclineDumbbell = ExerciseReference.content(id: "incline-bench-press-dumbbell")
    private let flatBench = [Fix.done(Fix.bench, 60, 10), Fix.done(Fix.bench, 60, 9), Fix.done(Fix.bench, 60, 8)]

    private func profile(_ access: EquipmentAccess) -> UserProfile {
        var profile = Fix.profile()
        profile.equipmentAccess = access
        return profile
    }

    /// Le développé couché : 60 kg × 11, 10, 9, la première série validée.
    private func benchSession() -> LiveSession {
        var session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench, rpe: 7.5, rest: 150)]), nil),
                                  history: [Fix.bench: flatBench])
        let bench = session.exercises[0]
        session.applyStructure(.validate(exercise: bench.id, set: bench.sets[0].id), now: .t0)
        return session
    }

    @Test func theContentAlternativesComeFirst() {
        let picked = ReplacementPlanner.alternatives(for: Fix.bench, directory: Fix.directory, profile: profile(.fullGym),
                                                     excluding: [])
        #expect(picked.map(\.reference) == [chestPress, dumbbellBench, .content(id: "incline-chest-press-machine")])
    }

    @Test func alternativesFollowTheEquipmentAndSkipWhatIsInTheSession() {
        let home = ReplacementPlanner.alternatives(for: Fix.bench, directory: Fix.directory, profile: profile(.homeGym),
                                                   excluding: [inclineDumbbell])
        #expect(home.first?.reference == dumbbellBench)
        #expect(home.allSatisfy { EquipmentAccess.homeGym.allowedEquipment.contains($0.equipment) })
        #expect(!home.contains { $0.reference == inclineDumbbell || $0.reference == Fix.bench })
        #expect(home.count <= ReplacementPlanner.alternativeCount)
    }

    @Test func withoutHistoryTheReplacementTakesTheEquivalentLoad() throws {
        let session = benchSession()
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: dumbbellBench, reason: .machineBusy, directory: Fix.directory, history: [],
            settings: nil, profile: Fix.profile(), policy: session.policy))
        // Deux séries restaient, de 10 et 9 répétitions : même nombre, même repos, même plafond de RPE.
        let working = replacement.sets.filter { $0.setType == .working }
        #expect(working.count == 2)
        let load = try #require(working.first?.proposed.weightKg)
        #expect(load > 0 && load < 60)
        #expect(working.allSatisfy { $0.proposed.weightKg == load && $0.weightKg == load && !$0.isEdited })
        #expect(replacement.restSeconds == session.exercises[0].restSeconds)
        #expect(replacement.rpeCap == session.exercises[0].rpeCap)
        #expect(replacement.replacedExercise == Fix.bench && replacement.replacementReason == .machineBusy)
        #expect(replacement.dayNote == "Remplace Développé couché à la barre · charge estimée, à ajuster")
    }

    /// La charge équivalente s'arrondit sur la barre retenue pour l'exercice remplaçant, pas sur la barre devinée (issue #153).
    @Test func theEquivalentLoadRoundsOnTheChosenBarOfTheReplacement() throws {
        let press = ExerciseReference.content(id: "overhead-press-barbell")
        let session = benchSession()
        var profile = Fix.profile()
        profile.womenBarWeightKg = 16
        let chosen = ExerciseSettings(exercise: press, barType: .women, createdAt: .t0, updatedAt: .t0)
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: press, reason: .other, directory: Fix.directory, history: [],
            settings: chosen, profile: profile, policy: session.policy))
        let load = try #require(replacement.sets.first { $0.setType == .working }?.proposed.weightKg)
        // Barre de 16 kg et disques de 1,25 kg : 16 + 2,5 × n, ce que la barre olympique de 20 kg ne donne jamais.
        #expect((load - 16).truncatingRemainder(dividingBy: 2.5) == 0)
    }

    /// Un remplaçant dont le RPE est coupé ne reprend pas le plafond de RPE de l'exercice remplacé.
    @Test func aReplacementWithoutRPEHasNoRPECap() throws {
        let day = Fix.day([Fix.exercise(Fix.bench, rpe: 8, rest: 120)])
        let session = Fix.session(Fix.launch(day, .moderateFatigue), history: [Fix.bench: flatBench])
        #expect(session.exercises[0].rpeCap == 7.5)
        let off = ExerciseSettings(exercise: dumbbellBench, rpeEnabled: false, createdAt: .t0, updatedAt: .t0)
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: dumbbellBench, reason: .other, directory: Fix.directory, history: [],
            settings: off, profile: Fix.profile(), policy: session.policy))
        #expect(replacement.rpeCap == nil && !replacement.asksRPE)
    }

    @Test func withHistoryTheReplacementUsesItsOwnValues() throws {
        let session = benchSession()
        let history = [Fix.done(chestPress, 50, 9), Fix.done(chestPress, 50, 9)]
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: chestPress, reason: .pain, directory: Fix.directory, history: history,
            settings: nil, profile: Fix.profile(), policy: session.policy))
        #expect(replacement.sets.first?.proposed.weightKg == 50)
        #expect(replacement.dayNote == "Remplace Développé couché à la barre")
        #expect(replacement.lastTimeText != nil)
    }

    @Test func nothingLeftToReplaceGivesNoReplacement() {
        var session = benchSession()
        let bench = session.exercises[0]
        for set in bench.sets.dropFirst() {
            session.applyStructure(.validate(exercise: bench.id, set: set.id), now: .t0)
        }
        #expect(ReplacementPlanner.replacement(of: session.exercises[0], with: dumbbellBench, reason: .other,
                                               directory: Fix.directory, history: [], settings: nil, profile: Fix.profile(),
                                               policy: session.policy) == nil)
    }

    @Test func validatedSetsStayAndTheReplacementFollows() throws {
        var session = benchSession()
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: dumbbellBench, reason: .machineBusy, directory: Fix.directory, history: [],
            settings: nil, profile: Fix.profile(), policy: session.policy))
        session.applyStructure(.replaceExercise(session.exercises[0].id, with: replacement), now: .t0)
        #expect(session.exercises.map(\.exercise) == [Fix.bench, dumbbellBench])
        #expect(session.exercises[0].sets.count == 1 && session.exercises[0].sets[0].completedAt != nil)
    }

    /// Issue #204 : un double appui applique deux fois le même remplacement. Le remplaçant déjà dans la séance est ignoré.
    @Test func replacingTwiceWithTheSameReplacementInsertsItOnce() throws {
        var session = benchSession()
        let bench = session.exercises[0].id
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: dumbbellBench, reason: .machineBusy, directory: Fix.directory, history: [],
            settings: nil, profile: Fix.profile(), policy: session.policy))
        session.applyStructure(.replaceExercise(bench, with: replacement), now: .t0)
        let once = session
        session.applyStructure(.replaceExercise(bench, with: replacement), now: .t0)
        #expect(session == once)
        #expect(session.exercises.map(\.exercise) == [Fix.bench, dumbbellBench])
    }

    /// Deux remplaçants planifiés avant le premier remplacement (deux choix dans la bibliothèque) : le second n'a plus rien à
    /// remplacer, l'exercice d'origine ne garde que ses séries validées.
    @Test func aSecondReplacementOfAnExerciseWithNothingLeftIsIgnored() throws {
        var session = benchSession()
        let bench = session.exercises[0]
        func planned(_ reference: ExerciseReference) throws -> LiveExercise {
            try #require(ReplacementPlanner.replacement(
                of: bench, with: reference, reason: .machineBusy, directory: Fix.directory, history: [], settings: nil,
                profile: Fix.profile(), policy: session.policy))
        }
        let (first, second) = (try planned(dumbbellBench), try planned(chestPress))
        session.applyStructure(.replaceExercise(bench.id, with: first), now: .t0)
        session.applyStructure(.replaceExercise(bench.id, with: second), now: .t0)
        #expect(session.exercises.map(\.exercise) == [Fix.bench, dumbbellBench])
    }

    @Test func replacingInPlaceTwiceKeepsOneReplacement() throws {
        var session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench, order: 0), Fix.exercise(Fix.pecDeck, order: 1)]),
                                             nil), history: [Fix.bench: flatBench])
        let bench = session.exercises[0].id
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: chestPress, reason: .pain, directory: Fix.directory, history: [],
            settings: nil, profile: Fix.profile(), policy: session.policy))
        session.applyStructure(.replaceExercise(bench, with: replacement), now: .t0)
        session.applyStructure(.replaceExercise(bench, with: replacement), now: .t0)
        #expect(session.exercises.map(\.exercise) == [chestPress, Fix.pecDeck])
    }

    @Test func anUntouchedExerciseIsReplacedInPlace() throws {
        let session0 = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench, order: 0), Fix.exercise(Fix.pecDeck, order: 1)]),
                                              nil), history: [Fix.bench: flatBench])
        var session = session0
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: chestPress, reason: .pain, directory: Fix.directory, history: [],
            settings: nil, profile: Fix.profile(), policy: session.policy))
        session.applyStructure(.replaceExercise(session.exercises[0].id, with: replacement), now: .t0)
        #expect(session.exercises.map(\.exercise) == [chestPress, Fix.pecDeck])
    }

    @Test func anExerciseReplacedInPlaceStaysAmongTheUsedExercises() throws {
        var session = Fix.session(Fix.launch(Fix.day([Fix.exercise(Fix.bench, order: 0), Fix.exercise(Fix.pecDeck, order: 1)]),
                                             nil), history: [Fix.bench: flatBench])
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: chestPress, reason: .machineBusy, directory: Fix.directory, history: [],
            settings: nil, profile: Fix.profile(), policy: session.policy))
        session.applyStructure(.replaceExercise(session.exercises[0].id, with: replacement), now: .t0)
        #expect(session.exercises.map(\.exercise) == [chestPress, Fix.pecDeck])
        #expect(session.usedExercises == [Fix.bench, chestPress, Fix.pecDeck])
    }

    @Test func savedSetsRememberWhatTheyReplaced() throws {
        var session = benchSession()
        let replacement = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: dumbbellBench, reason: .machineBusy, directory: Fix.directory, history: [],
            settings: nil, profile: Fix.profile(), policy: session.policy))
        session.applyStructure(.replaceExercise(session.exercises[0].id, with: replacement), now: .t0)
        let added = session.exercises[1]
        session.applyStructure(.validate(exercise: added.id, set: added.sets[0].id), now: .t1)
        let saved = session.workoutSession(status: .completed, endedAt: .t1, overallRPE: nil, note: nil, savedAt: .t1)
        #expect(saved.sets.map(\.exercise) == [Fix.bench, dumbbellBench])
        #expect(saved.sets[0].replacedExercise == nil)
        #expect(saved.sets[1].replacedExercise == Fix.bench && saved.sets[1].replacementReason == .machineBusy)
    }
}

/// Un exercice tenu se compte en secondes : le remplaçant garde l'unité, ou repart de la fourchette d'un exercice ajouté.
extension ReplacementTests {
    private var skiErg: ExerciseReference { .content(id: "ski-erg") }
    private var rowing: ExerciseReference { .content(id: "rowing-machine") }
    private var wallBall: ExerciseReference { .content(id: "wall-ball") }
    private var sledPush: ExerciseReference { .content(id: "sled-push") }

    private func liveSession(_ reference: ExerciseReference, reps: ClosedRange<Int>) -> LiveSession {
        Fix.session(Fix.launch(Fix.day([Fix.exercise(reference, sets: 4, reps: reps)]), nil))
    }

    private func workingSets(replacing reference: ExerciseReference, reps: ClosedRange<Int>,
                             with replacement: ExerciseReference) throws -> [LiveSet] {
        let session = liveSession(reference, reps: reps)
        let replaced = try #require(ReplacementPlanner.replacement(
            of: session.exercises[0], with: replacement, reason: .machineBusy, directory: Fix.directory, history: [],
            settings: nil, profile: Fix.profile(), policy: session.policy))
        return replaced.sets.filter { $0.setType == .working }
    }

    @Test func aTimedReplacementKeepsTheSeconds() throws {
        // 4 × 60 s de SkiErg font 4 × 60 s de rameur, pas 4 × 8 s.
        let sets = try workingSets(replacing: skiErg, reps: 60...60, with: rowing)
        #expect(sets.map(\.proposed.durationSeconds) == [60, 60, 60, 60])
        #expect(sets.allSatisfy { $0.proposed.reps == nil && $0.proposed.weightKg == nil })
        let skiErgs = liveSession(skiErg, reps: 60...60)
        #expect(ReplacementPlanner.targetRange(of: skiErgs.exercises[0].sets, from: skiErgs.exercises[0], to: true) == 60...60)
    }

    @Test func repsReplacedByATimedExerciseStartFromTheAddedSeconds() throws {
        // 4 × 15–20 wall balls ne font pas 4 × 15–20 s de traîneau : 30 à 60 s, comme un exercice ajouté.
        let sets = try workingSets(replacing: wallBall, reps: 15...20, with: sledPush)
        #expect(sets.map(\.proposed.durationSeconds) == [30, 30, 30, 30])
        #expect(sets.allSatisfy { $0.proposed.reps == nil && $0.proposed.weightKg == nil })
        let wallBalls = liveSession(wallBall, reps: 15...20)
        #expect(ReplacementPlanner.targetRange(of: wallBalls.exercises[0].sets, from: wallBalls.exercises[0], to: true) == 30...60)
        // Le SkiErg est une machine de cardio : il prend sa cible par défaut, une série de 10 min.
        #expect(try workingSets(replacing: wallBall, reps: 15...20, with: skiErg).map(\.proposed.durationSeconds) == [600])
    }

    @Test func secondsReplacedByARepsExerciseStartFromTheAddedReps() throws {
        let sets = try workingSets(replacing: sledPush, reps: 60...60, with: wallBall)
        #expect(sets.map(\.proposed.reps) == [8, 8, 8, 8])
        #expect(sets.allSatisfy { $0.proposed.durationSeconds == nil })
        let skiErgs = liveSession(skiErg, reps: 60...60)
        #expect(ReplacementPlanner.targetRange(of: skiErgs.exercises[0].sets, from: skiErgs.exercises[0], to: false) == 8...12)
    }
}
