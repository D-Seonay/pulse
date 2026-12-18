import Foundation
import PulseContent
import PulseDomain
import Testing

/// Les illustrations embarquées (#183) : chaque référence existe, chaque pose est plausible, les exercices des programmes
/// embarqués en ont tous une, et le fichier reste léger (tout est vectoriel).
@Suite("Illustrations embarquées")
struct BundledIllustrationsTests {
    private let library: ContentLibrary

    init() throws {
        library = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    }

    @Test("chaque référence d'illustration existe et le validateur n'a rien à redire")
    func everyReferenceResolves() {
        for exercise in library.exercises {
            if let id = exercise.illustration {
                #expect(library.illustration(id: id) != nil, Comment(rawValue: "\(exercise.id) → \(id)"))
            }
        }
        let issues = ContentValidator.issues(in: library).filter { $0.rule == .illustration }
        #expect(issues.isEmpty, Comment(rawValue: issues.map(\.description).joined(separator: "\n")))
    }

    @Test("chaque exercice des programmes embarqués a une illustration")
    func programExercisesAreIllustrated() {
        let ids = Set(library.programTemplates.flatMap { $0.days.flatMap { $0.exercises.map(\.exercise) } })
        #expect(ids.count >= 40)
        let missing = ids.filter { library.illustration(forExerciseID: $0) == nil }.sorted()
        #expect(missing.isEmpty, Comment(rawValue: missing.joined(separator: ", ")))
    }

    @Test("tout le catalogue est illustré")
    func wholeCatalogIsIllustrated() {
        let missing = library.activeExercises.filter { library.illustration(for: $0) == nil }.map(\.id)
        #expect(missing.isEmpty, Comment(rawValue: missing.joined(separator: ", ")))
    }

    @Test("chaque illustration est plausible et sans NaN tout au long du mouvement, pas seulement au départ et à l'arrivée")
    func posesArePlausibleAndFinite() {
        for illustration in library.illustrations {
            let issues = PosePlausibility.issues(in: illustration)
            #expect(issues.isEmpty, Comment(rawValue: "\(illustration.id) : \(issues.joined(separator: " ; "))"))
            for step in 1...9 {
                let frame = PoseKeyframe.interpolate(illustration.start, illustration.end, progress: Double(step) / 10,
                                                     view: illustration.view)
                let frameIssues = PosePlausibility.frameIssues(frame, view: illustration.view)
                let detail = "\(illustration.id) à t = 0,\(step) : \(frameIssues.joined(separator: " ; "))"
                #expect(frameIssues.isEmpty, Comment(rawValue: detail))
            }
            for step in 0...10 {
                let joints = PoseKinematics.joints(for: illustration, progress: Double(step) / 10)
                #expect(joints.points.count == PoseJoint.allCases.count)
                #expect(joints.points.values.allSatisfy { $0.x.isFinite && $0.y.isFinite }, Comment(rawValue: illustration.id))
            }
        }
    }

    @Test("back squat: elbows stay below the shoulders and the hands on the bar, never raised over the head")
    func backSquatArmsStayDown() throws {
        let squat = try #require(library.illustrations.first { $0.id == "back-squat" })
        for step in 0...10 {
            let joints = PoseKinematics.joints(for: squat, progress: Double(step) / 10)
            let bar = joints.point(try #require(squat.load.first))
            for (elbow, hand) in [(PoseJoint.elbowNear, PoseJoint.handNear), (.elbowFar, .handFar)] {
                #expect(joints[elbow].y > joints[.neck].y + 2, Comment(rawValue: "t = \(step) : \(elbow.rawValue)"))
                #expect(hypot(joints[hand].x - bar.x, joints[hand].y - bar.y) < 1.5, Comment(rawValue: "t = \(step) : \(hand.rawValue)"))
            }
        }
    }

    @Test("chaque illustration se décrit en français et en anglais")
    func descriptionsAreBilingual() {
        for illustration in library.illustrations {
            #expect(!illustration.description.fr.isEmpty && !(illustration.description.en ?? "").isEmpty,
                    Comment(rawValue: illustration.id))
            #expect(illustration.description.fr != illustration.description.en, Comment(rawValue: illustration.id))
        }
    }

    @Test("le fichier des illustrations reste sous 200 Ko et le catalogue passe au schéma 2")
    func budget() throws {
        let url = try #require(ContentLibrary.resourceBundle.url(forResource: "exercise-illustrations", withExtension: "json"))
        let size = try #require(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        #expect(size < 200_000)
        let catalogURL = try #require(ContentLibrary.resourceBundle.url(forResource: "exercises", withExtension: "json"))
        let catalog = try JSONDecoder().decode(ExerciseCatalog.self, from: Data(contentsOf: catalogURL))
        #expect(catalog.schemaVersion == 2)
    }

    @Test("un fichier d'illustrations absent ou illisible donne zéro illustration, pas un plantage")
    func missingOrBrokenIllustrationsFallBackToNone() throws {
        #expect(ContentLibrary.loadIllustrations(from: Bundle.main).isEmpty)
        #expect(ContentLibrary.decodeIllustrations(Data("{ pas du json".utf8)).isEmpty)
        let url = try #require(ContentLibrary.resourceBundle.url(forResource: "exercise-illustrations", withExtension: "json"))
        #expect(ContentLibrary.decodeIllustrations(try Data(contentsOf: url)).count == library.illustrations.count)
    }

    @Test("sans ses illustrations, le catalogue ne passe plus le validateur")
    func validatorFlagsAMissingIllustrationFile() {
        let stripped = ContentLibrary(catalog: ExerciseCatalog(schemaVersion: 2, contentVersion: library.contentVersion,
                                                               exercises: library.exercises), templates: library.programTemplates)
        #expect(ContentValidator.issues(in: stripped).contains { $0.rule == .illustration })
    }

    @Test("les exercices d'un même mouvement partagent leur illustration")
    func illustrationsAreShared() {
        #expect(library.illustrations.count < library.exercises.count)
        #expect(library.exercise(id: "bench-press-barbell")?.illustration == library.exercise(id: "bench-press-dumbbell")?.illustration)
        #expect(library.illustration(forExerciseID: "does-not-exist") == nil)
    }
}

private let countRules: Set<ContentRule> = [.exerciseCount, .patternPopulation]

private func illustration(_ id: String,
                          description: LocalizedText = LocalizedText(fr: "Debout.", en: "Standing.")) -> ExerciseIllustration {
    let pose = PoseKeyframe(at: PosePoint(x: 50, y: 76.4), torso: -90, arms: [PoseArm(upper: 90, fore: 90)],
                            legs: [PoseLeg(thigh: 90, shin: 90)])
    return ExerciseIllustration(id: id, anchor: .ankleNear, start: pose, end: pose, description: description)
}

private func library(_ exercises: [Exercise], illustrations: [ExerciseIllustration]) -> ContentLibrary {
    ContentLibrary(catalog: ExerciseCatalog(schemaVersion: 2, contentVersion: "1.0.0", exercises: exercises), templates: [],
                   illustrations: illustrations)
}

@Test func validatorRejectsUnknownUnusedAndBrokenIllustrations() {
    var exercises = Fixtures.fourExercises(pattern: .squat)
    exercises[0].illustration = "standing"
    exercises[1].illustration = "missing"
    var broken = illustration("broken", description: LocalizedText(fr: "Cassé."))
    broken.end.legs = [PoseLeg(thigh: 90, shin: 30)]
    exercises[2].illustration = "broken"
    let issues = ContentValidator.issues(in: library(exercises, illustrations: [illustration("standing"), illustration("unused"), broken]),
                                         ignoring: countRules)
    let messages = issues.filter { $0.rule == .illustration }.map(\.description)
    #expect(messages.contains { $0.contains("p-2") && $0.contains("illustration inconnue : missing") })
    #expect(messages.contains { $0.contains("unused") && $0.contains("utilisée par aucun exercice") })
    #expect(messages.contains { $0.contains("broken") && $0.contains("anglaise manquante") })
    #expect(messages.contains { $0.contains("broken") && $0.contains("genou") })
    #expect(!messages.contains { $0.contains("[illustration] standing") })
}

@Test func exercisesWithoutIllustrationStayValid() {
    let issues = ContentValidator.issues(in: library(Fixtures.fourExercises(pattern: .squat), illustrations: []), ignoring: countRules)
    #expect(issues.isEmpty)
}
