// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseServices
@testable import SupplementsFeature
import Testing

/// « Dose selon mon poids » dans le formulaire (#182) : le ratio vient de l'utilisateur, Pulse ne fait que le calcul.
struct SupplementDraftPerKgTests {
    private func creatine() -> SupplementDraft {
        var draft = SupplementDraft()
        draft.name = "Créatine"
        draft.unit = .gram
        draft.setPerKg(true, weightKg: 75)
        draft.ratio = 0.1
        return draft
    }

    @Test func aRatioMakesTheDoseFromTheWeight() {
        let draft = creatine()
        #expect(draft.computedDose(weightKg: 75) == 7.5)
        #expect(draft.effectiveDose(weightKg: 75) == 7.5)
        #expect(draft.problem(weightKg: 75) == nil)
        #expect(draft.perKgPreview(weightKg: 75, units: PulseUnits(weightUnit: .kg)) == "75 kg × 0,1 g/kg = 7,5 g")
    }

    @Test func theSavedSupplementKeepsTheRatioAndTheComputedDose() {
        let supplement = creatine().supplement(existing: nil, order: 0, now: .now, weightKg: 82)
        #expect(supplement.doseMode == .perKg(ratio: 0.1))
        #expect(supplement.dose == 8)
        let reopened = SupplementDraft(supplement)
        #expect(reopened.perKg && reopened.ratio == 0.1 && reopened.dose == 8)
    }

    @Test func aFixedDoseSavesNoRatio() {
        var draft = creatine()
        draft.setPerKg(false, weightKg: 75)
        let supplement = draft.supplement(existing: nil, order: 0, now: .now, weightKg: 75)
        #expect(supplement.doseMode == .fixed && supplement.dosePerKg == nil)
        // La dose calculée remplit le champ vide de la dose fixe.
        #expect(supplement.dose == 7.5)
    }

    @Test func problemsOfAPerKgDose() {
        var draft = creatine()
        draft.ratio = nil
        #expect(draft.problem(weightKg: 75) == "Indique ton ratio par kilo.")
        draft.ratio = 0
        #expect(draft.problem(weightKg: 75) == "Indique ton ratio par kilo.")
        draft.ratio = 0.1
        #expect(draft.problem(weightKg: nil) == "Ajoute ton poids pour calculer ta dose.")
        // Un complément déjà enregistré garde sa dernière dose calculée tant qu'aucun poids n'est connu.
        draft.dose = 7.5
        #expect(draft.problem(weightKg: nil) == nil)
        #expect(draft.effectiveDose(weightKg: nil) == 7.5)
        draft.unit = .serving
        #expect(draft.problem(weightKg: 75) == "Choisis une unité de quantité pour une dose selon ton poids.")
    }

    @Test func servingsSwitchToGramsAndAreNotOffered() {
        var draft = SupplementDraft()
        draft.unit = .serving
        #expect(draft.availableUnits.contains(.serving))
        draft.setPerKg(true, weightKg: 75)
        #expect(draft.unit == .gram && !draft.availableUnits.contains(.serving))
    }

    /// Aucune suggestion du catalogue ne remplit un ratio ni n'allume la dose selon le poids.
    @Test func suggestionsNeverFillARatio() {
        for suggestion in SupplementCatalog.suggestions {
            var draft = SupplementDraft()
            draft.apply(suggestion)
            #expect(!draft.perKg && draft.ratio == nil && draft.dose == nil, Comment(rawValue: suggestion.id))
            var perKg = creatine()
            perKg.apply(suggestion)
            #expect(perKg.ratio == 0.1, Comment(rawValue: suggestion.id))
        }
    }

    @Test func theHealthNoteSaysTheComputedDose() {
        var draft = SupplementDraft()
        draft.name = "Caféine"
        draft.unit = .mg
        draft.setPerKg(true, weightKg: 75)
        draft.ratio = 3
        draft.healthType = .caffeine
        #expect(draft.healthNote(weightKg: 75)?.contains(SupplementText.dose(230, unit: .mg)) == true)
    }

    @Test func labelsAndDisclaimer() {
        #expect(SupplementLabels.ratioUnit(.iu) == "UI/kg")
        #expect(SupplementLabels.ratioUnitSpoken(.gram) == "grammes par kilo")
        #expect(SupplementLabels.perKgPreviewSpoken(dose: 7.5, ratio: 0.1, unit: .gram, weight: "75 kg")
            == "Dose calculée : 7,5 grammes, pour 75 kg à 0,1 gramme par kilo")
        #expect(SupplementLabels.disclaimer.contains("ratio que tu indiques"))
        #expect(SupplementLabels.disclaimer.hasPrefix("Pulse ne propose pas de dose."))
    }

    @Test func labelsInEnglish() {
        AppLanguage.inEnglish {
            #expect(SupplementLabels.ratioUnit(.iu) == "IU/kg")
            #expect(SupplementLabels.ratioUnitSpoken(.gram) == "grams per kilogram")
            #expect(SupplementLabels.perKgPreviewSpoken(dose: 7.5, ratio: 0.1, unit: .gram, weight: "165 lb")
                == "Calculated dose: 7.5 grams, for 165 lb at 0.1 grams per kilogram")
            #expect(SupplementLabels.disclaimer.contains("ratio you enter"))
        }
    }
}

/// Le modèle : le poids du jour, l'enregistrement d'une dose selon le poids et la pesée ajoutée depuis le formulaire.
@MainActor
struct SupplementsModelPerKgTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    private let now = DateComponents(calendar: Self.calendar, timeZone: Self.calendar.timeZone, year: 2026, month: 11, day: 20,
                                     hour: 9).date!
    private let repository = InMemorySupplementRepository()
    private let measurements = InMemoryBodyMeasurementRepository()
    private let profiles = InMemoryProfileRepository()
    private let log = AnnouncementLog()

    private func makeModel(withBody: Bool = true) -> SupplementsModel {
        let now = now
        let service = SupplementService(supplements: repository, programs: InMemoryProgramRepository(), profiles: profiles,
                                        workouts: InMemoryWorkoutRepository(), reminders: nil, health: nil,
                                        measurements: measurements, calendar: Self.calendar, now: { now })
        let body = withBody ? BodyService(measurements: measurements, profiles: profiles, calendar: Self.calendar, now: { now }) : nil
        let model = SupplementsModel(environment: SupplementsEnvironment(
            service: service, notifications: StubNotificationAuthorizer(granted: true), body: body, calendar: Self.calendar,
            now: { now }))
        let log = log
        model.announce = { text, isError in log.entries.append((text, isError)) }
        return model
    }

    private func perKgDraft() -> SupplementDraft {
        var draft = SupplementDraft()
        draft.name = "Créatine"
        draft.unit = .gram
        draft.reminder = false
        draft.setPerKg(true, weightKg: nil)
        draft.ratio = 0.1
        return draft
    }

    @Test func withoutWeightAPerKgDoseCannotBeSavedUntilAWeighIn() async throws {
        let model = makeModel()
        await model.load()
        #expect(model.weightKg == nil && model.canAddWeight)
        #expect(model.problem(of: perKgDraft()) != nil)
        #expect(await !model.save(perKgDraft(), editing: nil))

        #expect(await model.addWeight(kilograms: 75))
        #expect(model.weightKg == 75 && model.weighInError == nil)
        #expect(try await measurements.measurements(from: .distantPast, to: .distantFuture).map(\.source) == [.manual])

        #expect(model.problem(of: perKgDraft()) == nil)
        #expect(await model.save(perKgDraft(), editing: nil))
        let saved = try #require(try await repository.supplements(includeArchived: true).first)
        #expect(saved.doseMode == .perKg(ratio: 0.1) && saved.dose == 7.5)
        #expect(model.overview.supplements.first?.dose == 7.5)
    }

    @Test func aWeightOutOfRangeIsRefused() async throws {
        let model = makeModel()
        #expect(await !model.addWeight(kilograms: 10))
        #expect(model.weighInError == "Entre un poids entre 20 et 400 kilos.")
        #expect(log.entries.last?.isError == true)
        #expect(try await measurements.measurements(from: .distantPast, to: .distantFuture).isEmpty)
        model.clearWeighInError()
        #expect(model.weighInError == nil)
    }

    @Test func noWeighInWithoutTheBodyService() async {
        let model = makeModel(withBody: false)
        #expect(!model.canAddWeight)
        #expect(await !model.addWeight(kilograms: 75))
    }
}
// swiftlint:enable force_unwrapping
