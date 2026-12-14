import Foundation
import PulseContent
import PulseDomain
import Testing

private func check(_ raw: String, _ name: String) {
    #expect(!name.isEmpty && name != raw, Comment(rawValue: raw))
}

@Test func everyEnumHasALocalizedName() {
    for item in Muscle.allCases { check(item.rawValue, item.localizedName) }
    for item in Equipment.allCases { check(item.rawValue, item.localizedName) }
    for item in MovementPattern.allCases { check(item.rawValue, item.localizedName) }
    for item in BodyRegion.allCases { check(item.rawValue, item.localizedName) }
    for item in LoadKind.allCases { check(item.rawValue, item.localizedName) }
    #expect(Muscle.chest.localizedName == "Pectoraux")
    #expect(Equipment.cable.localizedName == "Poulie")
    #expect(MovementPattern.horizontalPull.localizedName == "Tirage horizontal")
    #expect(MovementPattern.conditioning.localizedName == "Conditionnement")
    #expect(Equipment.medicineBall.localizedName == "Medicine ball")
}

@Test func runTypeAndFocusHaveFrenchNames() {
    #expect(RunType.allCases.map(\.localizedName) == ["Sortie facile", "Fractionné", "Sortie longue"])
    #expect(TrainingFocus.allCases.map(\.localizedName) == ["Force", "Équilibré", "Endurance"])
}

/// La version anglaise (#95) : le contenu embarqué est entièrement bilingue, et suit la langue de l'app.
@Test func bundledContentIsFullyBilingual() throws {
    let lib = try ContentLibrary.load(from: ContentLibrary.resourceBundle)
    for exercise in lib.exercises {
        #expect(exercise.cues.en?.count == exercise.cues.fr.count, Comment(rawValue: exercise.id))
        #expect(exercise.mistakes.en?.count == exercise.mistakes.fr.count, Comment(rawValue: exercise.id))
    }
    for template in lib.programTemplates {
        #expect(template.name.en != nil && template.summary.en != nil, Comment(rawValue: template.id))
        for day in template.days {
            #expect(day.name.en != nil, Comment(rawValue: "\(template.id) \(day.id)"))
        }
    }
    let english = Locale(identifier: "en_US")
    let bench = try #require(lib.exercise(id: "bench-press-barbell"))
    #expect(bench.name.localized(for: english) == "Barbell Bench Press")
    #expect(bench.name.localized == "Développé couché à la barre")
}
