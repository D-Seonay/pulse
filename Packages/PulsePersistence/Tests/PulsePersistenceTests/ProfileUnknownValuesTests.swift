import Foundation
import PulseDomain
@testable import PulsePersistence
import SwiftData
import Testing

/// Une version plus récente a écrit dans le profil des valeurs que celle-ci ne sait pas relire (#215) : un thème, une zone de
/// douleur, une ancienneté. Enregistrer le profil sans y toucher les laisse telles quelles ; les modifier ici les remplace.
@Test func savingTheProfileKeepsValuesItCannotRead() async throws {
    let container = try TestContainer.make()
    let repo = SwiftDataProfileRepository(modelContainer: container)
    try await repo.save(UserProfile(firstName: "Léa", painAreas: [.knees], createdAt: Fixed.t0, updatedAt: Fixed.t0))
    let unknownAreas = Data(#"["knees","elbows"]"#.utf8)
    let unknownRules = Data(#"["noRunAfterMoon"]"#.utf8)
    do {
        let context = ModelContext(container)
        let stored = try #require(try context.fetch(FetchDescriptor<StoredProfile>()).first)
        stored.theme = "néon"
        stored.appearance = "sépia"
        stored.sex = "autre"
        stored.strengthLevel = "élite"
        stored.equipmentAccess = "garage"
        stored.weightUnit = "stone"
        stored.trainingAge = "vétéran"
        stored.painAreas = unknownAreas
        stored.antiInterferenceRulesDisabled = unknownRules
        try context.save()
    }

    var profile = try #require(try await repo.load())
    #expect(profile.theme == .amber && profile.painAreas.isEmpty && profile.trainingAge == nil)
    profile.firstName = "Léa-Rose"
    profile.heightCm = 172
    try await repo.save(profile)
    try await repo.update { $0.defaultRestSeconds = 120 }

    let context = ModelContext(container)
    let stored = try #require(try context.fetch(FetchDescriptor<StoredProfile>()).first)
    #expect(stored.firstName == "Léa-Rose" && stored.heightCm == 172 && stored.defaultRestSeconds == 120)
    #expect(stored.theme == "néon" && stored.appearance == "sépia" && stored.sex == "autre")
    #expect(stored.strengthLevel == "élite" && stored.equipmentAccess == "garage" && stored.weightUnit == "stone")
    #expect(stored.trainingAge == "vétéran")
    #expect(stored.painAreas == unknownAreas && stored.antiInterferenceRulesDisabled == unknownRules)

    // Une valeur changée ici s'écrit ; les autres colonnes illisibles restent.
    try await repo.update {
        $0.theme = .amethyst
        $0.painAreas = [.wrists]
    }
    let after = try #require(try ModelContext(container).fetch(FetchDescriptor<StoredProfile>()).first)
    #expect(after.theme == Theme.amethyst.rawValue && after.appearance == "sépia" && after.trainingAge == "vétéran")
    #expect(CodableColumn.decode([PainArea].self, from: after.painAreas, default: []) == [.wrists])
    #expect(after.antiInterferenceRulesDisabled == unknownRules)
}

/// Un profil neuf écrit toutes ses colonnes, et chaque valeur relisible se remplace comme avant.
@Test func aNewProfileWritesEveryColumn() throws {
    var profile = UserProfile(sex: .female, restWeekdays: [.sunday], painAreas: [.knees], theme: .amethyst, appearance: .dark,
                              createdAt: Fixed.t0, updatedAt: Fixed.t0)
    profile.trainingAge = .twoToFiveYears
    profile.availablePlatesKg = [20, 10]
    let stored = StoredProfile(profile)
    #expect(stored.toDomain() == profile)
    #expect(stored.restWeekdays != nil && stored.availablePlatesKg != nil)

    profile.sex = .male
    profile.restWeekdays = []
    profile.trainingAge = nil
    profile.availablePlatesKg = [25]
    stored.apply(profile)
    #expect(stored.toDomain() == profile)
    #expect(stored.sex == Sex.male.rawValue && stored.trainingAge == nil)
}
