import Foundation
import PulseContent
import PulseDomain
import PulseLocaleTesting
import PulseServices
import Testing
@testable import TrainFeature

@Suite("Received program: what the sheet shows")
struct ReceivedProgramSummaryTests {
    private func summary(_ received: ReceivedProgram, created: Int = 0, active: Bool = false) -> ReceivedProgramSummary {
        ReceivedProgramSummary.make(received, library: .bundled, createdExercises: created, hasActiveProgram: active)
    }

    /// A program of one routine on Monday, with what its link left out.
    private func oneRoutine(droppedExercises: Int = 0, droppedDays: Int = 0) throws -> ReceivedProgram {
        var received = try ReceivedProgramSamples.received(SharedProgram(
            name: "Test", week: [0, nil, nil, nil, nil, nil, nil],
            days: [SharedProgramDay(name: "Jour", content: .strength([ReceivedProgramSamples.row()]))]))
        received.droppedExercises = droppedExercises
        received.droppedDays = droppedDays
        return received
    }

    // MARK: - The example of the design

    @Test("the example shows its name, its week, its days and their rows")
    func theExample() throws {
        let summary = summary(try ReceivedProgramSamples.received(), created: 1)
        #expect(summary.name == "Haut / Bas")
        #expect(summary.sessionsLine == "4 séances par semaine")
        #expect(summary.week.map(\.title) == ["Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi", "Dimanche"])
        #expect(summary.week.map(\.detail) == ["Haut", "Repos", "Bas", "Repos", "Haut", "Repos", "Footing"])
        #expect(summary.days.map(\.name) == ["Haut", "Bas", "Footing"])
        #expect(summary.days.map(\.isRun) == [false, false, true])
        #expect(summary.days.map { $0.rows.map(\.title) } == [
            ["Développé couché à la barre", "Tirage maison"], ["Pompes"], ["Sortie facile · 40 min"]
        ])
        #expect(summary.days.map { $0.rows.map(\.detail) } == [["4 × 6–10", "3 × 10–15"], ["Par série · 8–12"], [""]])
        #expect(summary.notices == ["1 exercice créé par l'expéditeur sera ajouté à tes exercices."])
        #expect(!summary.mentionsCurrentProgram)
    }

    @Test("the days of the sheet are those of the program, by their identifiers")
    func theDaysKeepTheirIdentifiers() throws {
        let received = try ReceivedProgramSamples.received()
        #expect(summary(received).days.map(\.id) == received.program.days.sorted { $0.order < $1.order }.map(\.id))
    }

    @Test("VoiceOver hears the week and the rows in words")
    func theRowsAreSpokenInWords() throws {
        let summary = summary(try ReceivedProgramSamples.received())
        #expect(summary.week.map(\.spoken) == [
            "lundi : Haut", "mardi : Repos", "mercredi : Bas", "jeudi : Repos", "vendredi : Haut", "samedi : Repos", "dimanche : Footing"
        ])
        #expect(summary.days.map { $0.rows.map(\.spoken) } == [
            ["Développé couché à la barre, 4 séries de 6 à 10 répétitions", "Tirage maison, 3 séries de 10 à 15 répétitions"],
            ["Pompes, par série, de 8 à 12 répétitions"],
            ["Sortie facile, 40 minutes"]
        ])
    }

    @Test("in English the catalog, the week and the notice are in English; the sender's names stay as sent")
    func theExampleInEnglish() throws {
        try AppLanguage.inEnglish {
            let summary = summary(try ReceivedProgramSamples.received(), created: 1)
            #expect(summary.name == "Haut / Bas")
            #expect(summary.sessionsLine == "4 workouts per week")
            #expect(summary.week.map(\.title) == ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"])
            #expect(summary.week.map(\.detail) == ["Haut", "Rest", "Bas", "Rest", "Haut", "Rest", "Footing"])
            #expect(summary.days.map(\.name) == ["Haut", "Bas", "Footing"])
            #expect(summary.days.map { $0.rows.map(\.title) } == [
                ["Barbell Bench Press", "Tirage maison"], ["Push-up"], ["Easy run · 40 min"]
            ])
            #expect(summary.days.map { $0.rows.map(\.detail) } == [["4 × 6–10", "3 × 10–15"], ["Per set · 8–12"], [""]])
            #expect(summary.notices == ["1 exercise created by the sender will be added to your exercises."])
        }
    }

    // MARK: - The week and the names

    @Test("a program with no training day in its week says no number of sessions")
    func aWeekOfRest() throws {
        let received = try ReceivedProgramSamples.received(SharedProgram(
            name: "Libre", week: Array(repeating: nil, count: 7),
            days: [SharedProgramDay(name: "Jour", content: .strength([ReceivedProgramSamples.row()]))]))
        let summary = summary(received)
        #expect(summary.sessionsLine == nil)
        #expect(summary.week.map(\.detail) == Array(repeating: "Repos", count: 7))
        #expect(summary.days.map(\.name) == ["Jour"])
    }

    @Test("one training day a week is said in the singular")
    func oneSessionAWeek() throws {
        let received = try oneRoutine()
        #expect(summary(received).sessionsLine == "1 séance par semaine")
        AppLanguage.inEnglish {
            #expect(summary(received).sessionsLine == "1 workout per week")
        }
    }

    @Test("a link without a name and a day without a name show « Programme reçu » and « Séance »")
    func aLinkWithoutNames() throws {
        let content = SharedProgram(name: "", week: [0, nil, nil, nil, nil, nil, nil],
                                    days: [SharedProgramDay(name: "", content: .strength([ReceivedProgramSamples.row()]))])
        let summary = summary(try ReceivedProgramSamples.received(content))
        #expect(summary.name == "Programme reçu")
        #expect(summary.days.map(\.name) == ["Séance"])
        #expect(summary.week.first?.detail == "Séance")
    }

    @Test("the days and their exercises come in the order of the program, whatever the order they are stored in")
    func theDaysAndTheirRowsAreInOrder() throws {
        var received = try ReceivedProgramSamples.received()
        received.program.days.reverse()
        for index in received.program.days.indices {
            received.program.days[index].exercises.reverse()
        }
        let summary = summary(received)
        #expect(summary.days.map(\.name) == ["Haut", "Bas", "Footing"])
        #expect(summary.days.first?.rows.map(\.title) == ["Développé couché à la barre", "Tirage maison"])
    }

    // MARK: - The rows

    @Test("an exercise counted in time shows seconds, from the catalog or from the link")
    func heldExercisesShowSeconds() throws {
        let content = SharedProgram(
            name: "Gainage", week: [0, nil, nil, nil, nil, nil, nil],
            days: [SharedProgramDay(name: "Tronc", content: .strength([
                ReceivedProgramSamples.row(.catalog("plank"), sets: 3, 30, 60),
                ReceivedProgramSamples.row(.custom(0), sets: 3, 30, 60),
                ReceivedProgramSamples.row(.custom(1), sets: 3, 10, 15)
            ]))],
            customExercises: [ReceivedProgramSamples.custom("Chaise", timed: true), ReceivedProgramSamples.custom("Tirage")])
        let rows = try #require(summary(try ReceivedProgramSamples.received(content)).days.first?.rows)
        #expect(rows.map(\.title) == ["Planche", "Chaise", "Tirage"])
        #expect(rows.map(\.detail) == ["3 × 30–60 s", "3 × 30–60 s", "3 × 10–15"])
        #expect(rows.map(\.spoken) == [
            "Planche, 3 séries de 30 à 60 secondes", "Chaise, 3 séries de 30 à 60 secondes", "Tirage, 3 séries de 10 à 15 répétitions"
        ])
    }

    @Test("a run named after its type does not repeat it")
    func aRunNamedAfterItsType() throws {
        let run = SharedProgramDay(name: "Sortie facile", content: .run(SharedProgramRun(type: "easy", minutes: 30)))
        let content = SharedProgram(name: "Course", week: [0, nil, nil, nil, nil, nil, nil], days: [run])
        let day = try #require(summary(try ReceivedProgramSamples.received(content)).days.first)
        #expect(day.isRun)
        #expect(day.rows.map(\.title) == ["30 min"])
        #expect(day.rows.map(\.spoken) == ["30 minutes"])
    }

    // MARK: - The notices

    @Test("the notices count what will be created and what was left out, each in its number")
    func theNoticesAgreeInNumber() throws {
        #expect(summary(try oneRoutine()).notices.isEmpty)
        #expect(summary(try oneRoutine(), created: 2).notices == ["2 exercices créés par l'expéditeur seront ajoutés à tes exercices."])
        #expect(summary(try oneRoutine(droppedExercises: 1)).notices == [
            "1 exercice inconnu de cette version n'est pas repris. Mets Pulse à jour pour l'avoir."
        ])
        #expect(summary(try oneRoutine(droppedExercises: 3)).notices == [
            "3 exercices inconnus de cette version ne sont pas repris. Mets Pulse à jour pour les avoir."
        ])
        #expect(summary(try oneRoutine(droppedDays: 1)).notices == [
            "1 course d'un type inconnu de cette version n'est pas reprise. Mets Pulse à jour pour l'avoir."
        ])
        #expect(summary(try oneRoutine(droppedDays: 2)).notices == [
            "2 courses d'un type inconnu de cette version ne sont pas reprises. Mets Pulse à jour pour les avoir."
        ])
    }

    @Test("with several notices: the created exercises, then the exercises left out, then the runs left out")
    func theNoticesAreInOrder() throws {
        let notices = summary(try oneRoutine(droppedExercises: 3, droppedDays: 1), created: 1).notices
        #expect(notices == [
            "1 exercice créé par l'expéditeur sera ajouté à tes exercices.",
            "3 exercices inconnus de cette version ne sont pas repris. Mets Pulse à jour pour les avoir.",
            "1 course d'un type inconnu de cette version n'est pas reprise. Mets Pulse à jour pour l'avoir."
        ])
    }

    @Test("the notices in English")
    func theNoticesInEnglish() throws {
        let one = try oneRoutine(droppedExercises: 1, droppedDays: 1)
        let several = try oneRoutine(droppedExercises: 3, droppedDays: 2)
        AppLanguage.inEnglish {
            #expect(summary(one, created: 2).notices == [
                "2 exercises created by the sender will be added to your exercises.",
                "1 exercise this version does not know is left out. Update Pulse to get it.",
                "1 run of a type this version does not know is left out. Update Pulse to get it."
            ])
            #expect(summary(several).notices == [
                "3 exercises this version does not know are left out. Update Pulse to get them.",
                "2 runs of a type this version does not know are left out. Update Pulse to get them."
            ])
        }
    }

    @Test("the line about the current program follows the user's state")
    func theCurrentProgramIsMentioned() throws {
        #expect(summary(try oneRoutine(), active: true).mentionsCurrentProgram)
        #expect(!summary(try oneRoutine(), active: false).mentionsCurrentProgram)
    }

    // MARK: - The texts

    @Test("the volume of an exercise is the first part of its summary, which does not change")
    func theVolumeOfAnExercise() {
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let plain = RoutineExercise(order: 0, exercise: bench, sets: 4, repsMin: 6, repsMax: 10, targetRPE: 8, restSeconds: 120)
        let perSet = RoutineExercise(order: 0, exercise: bench, sets: 3, repsMin: 4, repsMax: 12, targetRPE: 8, restSeconds: 120,
                                     setTargets: [SetTarget(repsMin: 4, repsMax: 6)])
        let held = RoutineExercise(order: 0, exercise: bench, sets: 3, repsMin: 30, repsMax: 60, targetRPE: 8, restSeconds: 90)
        #expect(TrainText.routineExerciseVolume(plain, tracksDuration: false) == "4 × 6–10")
        #expect(TrainText.routineExerciseVolume(perSet, tracksDuration: false) == "Par série · 4–12")
        #expect(TrainText.routineExerciseVolume(held, tracksDuration: true) == "3 × 30–60 s")
        #expect(TrainText.routineExerciseSummary(plain, tracksDuration: false) == "4 × 6–10 · RPE 8 · repos 2 min")
        #expect(TrainText.routineExerciseSummary(perSet, tracksDuration: false) == "Par série · 4–12 · RPE 8 · repos 2 min")
        #expect(TrainText.routineExerciseSummary(held, tracksDuration: true) == "3 × 30–60 s · RPE 8 · repos 1 min 30")
    }

    @Test("the volume of an exercise in words is the first part of what VoiceOver says of it, which does not change")
    func theVolumeOfAnExerciseInWords() {
        let bench = ExerciseReference.content(id: "bench-press-barbell")
        let plain = RoutineExercise(order: 0, exercise: bench, sets: 4, repsMin: 6, repsMax: 10, targetRPE: 8, restSeconds: 120)
        let perSet = RoutineExercise(order: 0, exercise: bench, sets: 3, repsMin: 4, repsMax: 12, targetRPE: 8, restSeconds: 120,
                                     setTargets: [SetTarget(repsMin: 4, repsMax: 6)])
        #expect(TrainText.routineExerciseVolumeSpoken(plain, tracksDuration: false) == "4 séries de 6 à 10 répétitions")
        #expect(TrainText.routineExerciseVolumeSpoken(perSet, tracksDuration: false) == "par série, de 4 à 12 répétitions")
        #expect(TrainText.routineExerciseSpoken(plain, tracksDuration: false) == "4 séries de 6 à 10 répétitions, RPE 8, repos 2 minutes")
        #expect(TrainText.routineExerciseSpoken(perSet, tracksDuration: false)
            == "par série, de 4 à 12 répétitions, RPE 8, repos 2 minutes")
    }

    @Test("the sentences of the sheet, in both languages")
    func theSentencesOfTheSheet() {
        #expect(TrainText.receivedProgramAdded == "Programme ajouté. Tu le retrouves dans Séance › Mon programme.")
        #expect(TrainText.receivedProgramNotAdded == "Pulse n'a pas pu ajouter ce programme.")
        #expect(TrainText.linkFromNewerVersion
            == "Ce lien a été créé avec une version plus récente de Pulse. Mets l'app à jour pour l'ouvrir.")
        #expect(TrainText.linkUnreadable == "Ce lien de programme est incomplet ou abîmé. Demande à la personne de te le renvoyer.")
        AppLanguage.inEnglish {
            #expect(TrainText.receivedProgramAdded == "Program added. You'll find it in Train › My program.")
            #expect(TrainText.receivedProgramNotAdded == "Pulse couldn't add this program.")
            #expect(TrainText.linkFromNewerVersion == "This link was made with a newer version of Pulse. Update the app to open it.")
            #expect(TrainText.linkUnreadable == "This program link is incomplete or damaged. Ask the person to send it again.")
        }
    }
}
