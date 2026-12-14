import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// La pesée ouverte dans la feuille : une nouvelle (`measurementID` nul) ou une saisie manuelle à modifier.
public struct WeighInDraft: Identifiable, Equatable {
    public let id: UUID
    public var measurementID: UUID?
    /// Le poids tapé, virgule ou point.
    public var weightText: String
    public var date: Date
    /// Le poids stocké qui a rempli le champ : relu tel quel (même texte), il est gardé, pour qu'une pesée en livres rouverte et
    /// réenregistrée ne passe pas de 80 kg à 80,01 kg.
    public var originalWeightKg: Double?

    public init(id: UUID = UUID(), measurementID: UUID? = nil, weightText: String = "", date: Date,
                originalWeightKg: Double? = nil) {
        self.id = id
        self.measurementID = measurementID
        self.weightText = weightText
        self.date = date
        self.originalWeightKg = originalWeightKg
    }

    /// Le poids tapé dans l'unité de l'app, ramené en kilos : « 78,4 » ou « 78.4 », espaces autour ignorés ; `nil` vide ou
    /// illisible.
    var weightKg: Double? {
        weightKg(units: .current)
    }

    /// Le poids tapé dans l'unité `units`, ramené en kilos.
    func weightKg(units: PulseUnits) -> Double? {
        if let originalWeightKg, weightText == ProfileUnits.weightText(kilograms: originalWeightKg, units: units) {
            return originalWeightKg
        }
        return ProfileUnits.typedValue(weightText).map { units.kilograms(displayed: $0) }
    }
}

/// L'état de l'écran Poids (spec M7 §14) : la tendance, les mesures de l'année et la feuille de pesée. Toutes les écritures
/// passent par `BodyService` ; après chacune, `onChanged` recharge la page Profil.
@MainActor
@Observable
public final class WeightModel {
    public private(set) var overview: BodyOverview?
    /// Les erreurs de l'écran : lecture, suppression.
    public private(set) var errorMessage: String?
    /// Un échec de l'écran de plus (lecture, suppression) : la même erreur revue est annoncée à nouveau.
    public private(set) var failureCount = 0
    /// Un échec de la feuille de plus : le poids refusé deux fois de suite est annoncé deux fois.
    public private(set) var editorFailureCount = 0
    /// Les erreurs de la feuille (poids refusé, date à venir, écriture ratée), affichées dans la feuille.
    public private(set) var editorError: String?
    public private(set) var hasLoaded = false
    public private(set) var isSaving = false
    public var editor: WeighInDraft?

    @ObservationIgnored let environment: ProfileEnvironment
    @ObservationIgnored private let onChanged: @MainActor () async -> Void

    public init(environment: ProfileEnvironment, onChanged: @escaping @MainActor () async -> Void) {
        self.environment = environment
        self.onChanged = onChanged
    }

    /// « Entre un poids entre 20 et 400 kilos. », ou les bornes en livres quand l'app est en livres.
    static var invalidWeightMessage: String {
        ProfileUnits.invalidWeightMessage(units: .current)
    }

    /// Relit les pesées. Une lecture qui échoue garde l'affichage précédent et le dit.
    public func load() async {
        do {
            overview = try await environment.body.overview()
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu lire tes pesées.", bundle: .module)
            failureCount += 1
        }
        hasLoaded = true
    }

    /// Ouvre la feuille sur une pesée datée de maintenant, préremplie du dernier poids mesuré : le poids bouge peu d'une pesée à
    /// l'autre. Vide sans pesée.
    public func startNew() {
        editorError = nil
        let last = overview?.measurements.lazy.compactMap(\.weightKg).first
        editor = WeighInDraft(weightText: last.map { ProfileUnits.weightText(kilograms: $0, units: .current) } ?? "",
                              date: environment.now(), originalWeightKg: last)
    }

    /// Ouvre la feuille sur une saisie manuelle ; une mesure Apple Santé ne se modifie pas.
    public func edit(_ measurement: BodyMeasurement) {
        guard measurement.source == .manual, let weight = measurement.weightKg else { return }
        editorError = nil
        editor = WeighInDraft(measurementID: measurement.id,
                              weightText: ProfileUnits.weightText(kilograms: weight, units: .current), date: measurement.date,
                              originalWeightKg: weight)
    }

    /// Ferme la feuille sans enregistrer ; son message part avec elle.
    public func closeEditor() {
        editor = nil
        editorError = nil
    }

    /// La feuille a fini de disparaître (« Annuler », balayage, enregistrement) : son message part, sauf si une nouvelle pesée
    /// s'est ouverte pendant l'animation.
    public func editorDismissed() {
        if editor == nil { editorError = nil }
    }

    /// Enregistre la feuille. Un poids hors de 20 à 400 kg (tapé dans l'unité de l'app) ou illisible, une date à venir ou une
    /// écriture ratée gardent la feuille ouverte avec son message.
    public func save() async {
        guard let draft = editor, !isSaving else { return }
        guard let weight = draft.weightKg, BodyService.weightRange.contains(weight) else {
            failEditor(Self.invalidWeightMessage)
            return
        }
        guard draft.date <= environment.now() else {
            failEditor(String(localized: "Choisis une date passée.", bundle: .module))
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            if let id = draft.measurementID {
                guard var measurement = overview?.measurements.first(where: { $0.id == id }) else {
                    throw BodyServiceError.notManual
                }
                measurement.weightKg = weight
                measurement.date = draft.date
                try await environment.body.updateManual(measurement)
            } else {
                try await environment.body.addManual(weightKg: weight, date: draft.date)
            }
        } catch BodyServiceError.invalidWeight {
            failEditor(Self.invalidWeightMessage)
            return
        } catch {
            failEditor(String(localized: "Pulse n'a pas pu enregistrer ta pesée.", bundle: .module))
            return
        }
        editorError = nil
        editor = nil
        await load()
        await onChanged()
    }

    /// Le poids visé tapé dans l'unité de l'app : « 75 » ou « 165,5 » ; un champ vide retire l'objectif. Un poids hors de 20 à
    /// 400 kg ou illisible, ou une écriture ratée, garde l'objectif d'avant et le dit. Rend le texte du champ après l'écriture.
    public func commitTarget(_ text: String) async -> String {
        let units = PulseUnits.current
        let stored = overview?.targetWeightKg
        let storedText = ProfileText.goalFieldText(stored, units: units)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Le texte du poids enregistré, relu tel quel : rien n'est écrit, pour qu'un objectif en livres ne dérive pas.
        guard trimmed != storedText else { return storedText }
        let kilograms: Double?
        if trimmed.isEmpty {
            kilograms = nil
        } else if let typed = ProfileUnits.typedValue(trimmed), BodyService.weightRange.contains(units.kilograms(displayed: typed)) {
            kilograms = units.kilograms(displayed: typed)
        } else {
            fail(Self.invalidWeightMessage)
            return storedText
        }
        do {
            try await environment.body.setTargetWeight(kilograms)
        } catch {
            fail(String(localized: "Pulse n'a pas pu enregistrer ton objectif.", bundle: .module))
            return storedText
        }
        errorMessage = nil
        await load()
        await onChanged()
        return ProfileText.goalFieldText(overview?.targetWeightKg, units: units)
    }

    /// Supprime une saisie manuelle ; une mesure Apple Santé reste (c'est Apple Santé qui l'efface).
    public func delete(_ measurement: BodyMeasurement) async {
        guard measurement.source == .manual else { return }
        do {
            try await environment.body.deleteManual(id: measurement.id)
        } catch {
            errorMessage = String(localized: "Pulse n'a pas pu supprimer la pesée.", bundle: .module)
            failureCount += 1
            return
        }
        await load()
        await onChanged()
    }

    private func fail(_ message: String) {
        errorMessage = message
        failureCount += 1
    }

    private func failEditor(_ message: String) {
        editorError = message
        editorFailureCount += 1
    }
}
