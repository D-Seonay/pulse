// swiftlint:disable force_unwrapping
import Foundation
import PulseDomain
import PulseLocaleTesting
import PulseServices
@testable import SupplementsFeature
import Testing

/// « Dose selon mon poids » in the form (#182): the ratio comes from the user, Pulse only does the calculation.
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
        #expect(supplement.dose == 8.25)
        let reopened = SupplementDraft(supplement)
        #expect(reopened.perKg && reopened.ratio == 0.1 && reopened.dose == 8.25)
    }

    @Test func aFixedDoseSavesNoRatio() {
        var draft = creatine()
        draft.setPerKg(false, weightKg: 75)
        let supplement = draft.supplement(existing: nil, order: 0, now: .now, weightKg: 75)
        #expect(supplement.doseMode == .fixed && supplement.dosePerKg == nil)
        // The computed dose fills the empty fixed dose field.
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
        // A dose typed beforehand is not a computed dose: without a weight, nothing is saved.
        draft.dose = 7.5
        #expect(draft.problem(weightKg: nil) == "Ajoute ton poids pour calculer ta dose.")
        #expect(draft.effectiveDose(weightKg: nil) == nil)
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

    /// Servings switch to grams for the per-kg dose, and come back to servings with a fixed dose.
    @Test func servingsComeBackWhenThePerKgDoseIsTurnedOff() {
        var draft = SupplementDraft()
        draft.unit = .serving
        draft.dose = 2
        draft.setPerKg(true, weightKg: 75)
        #expect(draft.unit == .gram)
        draft.setPerKg(false, weightKg: 75)
        #expect(draft.unit == .serving && draft.dose == 2)
        // A unit chosen in the meantime stays.
        draft.setPerKg(true, weightKg: 75)
        draft.unit = .mg
        draft.setPerKg(false, weightKg: 75)
        #expect(draft.unit == .mg)
    }

    /// A suggestion chosen under a ratio already entered keeps the ratio's unit: 3 mg/kg does not become 3 g/kg.
    @Test func aSuggestionKeepsTheUnitOfARatio() throws {
        var draft = SupplementDraft()
        draft.unit = .mg
        draft.setPerKg(true, weightKg: 75)
        draft.ratio = 3
        let gramSuggestion = try #require(SupplementCatalog.suggestions.first { $0.unit == .gram })
        draft.apply(gramSuggestion)
        #expect(draft.unit == .mg && draft.perKg && draft.ratio == 3)
        #expect(draft.availableUnits.contains(draft.unit))
    }

    /// A suggestion in servings under a per-kg dose: the picker never receives a unit absent from its list, and the
    /// fixed dose takes the suggestion's servings back.
    @Test func aServingSuggestionUnderAPerKgDoseStaysInTheList() throws {
        let serving = try #require(SupplementCatalog.suggestions.first { $0.unit == .serving })
        var draft = SupplementDraft()
        draft.unit = .gram
        draft.setPerKg(true, weightKg: 75)
        draft.apply(serving)
        #expect(draft.availableUnits.contains(draft.unit))
        draft.setPerKg(false, weightKg: 75)
        #expect(draft.unit == .serving)
    }

    /// Without a weight, the last computed dose is only valid for the ratio and unit that produced it.
    @Test func withoutWeightAChangedRatioOrUnitCannotBeSaved() {
        let saved = creatine().supplement(existing: nil, order: 0, now: .now, weightKg: 75)
        var draft = SupplementDraft(saved)
        #expect(draft.problem(weightKg: nil) == nil)
        #expect(draft.effectiveDose(weightKg: nil) == 7.5)

        draft.ratio = 0.2
        #expect(draft.effectiveDose(weightKg: nil) == nil)
        #expect(draft.problem(weightKg: nil) == "Sans poids, Pulse ne peut pas recalculer ta dose : ajoute ton poids.")
        #expect(draft.problem(weightKg: 75) == nil)
        draft.ratio = 0.1
        #expect(draft.problem(weightKg: nil) == nil)
        draft.unit = .mg
        #expect(draft.problem(weightKg: nil) == "Sans poids, Pulse ne peut pas recalculer ta dose : ajoute ton poids.")
    }

    /// A dose too small to be displayed blocks saving and suggests a smaller unit.
    @Test func aDoseTooSmallAsksForASmallerUnit() {
        var draft = creatine()
        draft.ratio = 0.002
        #expect(draft.effectiveDose(weightKg: 70) == nil)
        #expect(draft.problem(weightKg: 70) == "Dose trop petite pour être arrondie en g : indique ton ratio en mg/kg.")
        draft.unit = .microgram
        draft.ratio = 0.001
        #expect(draft.problem(weightKg: 70) == "Dose trop petite pour être arrondie : vérifie ton ratio.")
    }

    /// No catalog suggestion fills a ratio or turns on the per-kg dose.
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

    /// The weigh-in prompt: a typical weight, with the decimal separator of the language and in the app's unit.
    @Test func theWeighInPromptFollowsTheLocaleAndTheUnit() {
        #expect(SupplementLabels.weighInPrompt(units: PulseUnits(weightUnit: .kg)) == "78,4")
        #expect(SupplementLabels.weighInPrompt(units: PulseUnits(weightUnit: .lb)) == "172,8")
        AppLanguage.inEnglish {
            #expect(SupplementLabels.weighInPrompt(units: PulseUnits(weightUnit: .kg)) == "78.4")
            #expect(SupplementLabels.weighInPrompt(units: PulseUnits(weightUnit: .lb)) == "172.8")
        }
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

/// The model: the weight of the day, saving a per-kg dose and the weigh-in added from the form.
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
