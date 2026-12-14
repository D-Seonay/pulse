import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// L'état des compléments du jour (spec M5 §10), partagé par l'écran Compléments, la carte de l'accueil et celle du récap :
/// cocher d'un côté se voit de l'autre. Toutes les écritures passent par `SupplementService`.
@MainActor
@Observable
public final class SupplementsModel {
    /// Le formulaire ouvert : un nouveau complément, ou celui à modifier.
    public struct Editor: Identifiable, Equatable {
        public let id = UUID()
        public var supplement: Supplement?
    }

    public private(set) var overview: SupplementOverview
    public private(set) var errorMessage: String?
    /// L'erreur du formulaire ouvert (un enregistrement raté), affichée dans le formulaire plutôt que derrière lui.
    public private(set) var editorError: String?
    public private(set) var isSaving = false
    /// L'erreur de la pesée saisie depuis le formulaire (#182), affichée dans sa feuille.
    public private(set) var weighInError: String?
    /// Vrai après la première lecture : avant, la carte de l'accueil ne montre pas d'état vide.
    public private(set) var hasLoaded = false
    public var editor: Editor?

    @ObservationIgnored let environment: SupplementsEnvironment
    /// Dit une phrase à VoiceOver (une prise, un archivage, une erreur) ; les tests la remplacent. Le modèle est partagé par l'écran,
    /// la carte de l'accueil et le récap : l'annonce part une seule fois, d'ici.
    @ObservationIgnored var announce: @MainActor (_ text: String, _ isError: Bool) -> Void = { text, isError in
        PulseAnnouncement.post(text, isError: isError)
    }
    /// Les compléments en cours d'écriture : une deuxième touche sur la même coche attend la première.
    @ObservationIgnored private var toggling: Set<UUID> = []

    public init(environment: SupplementsEnvironment) {
        self.environment = environment
        overview = .empty(day: environment.calendar.startOfDay(for: environment.now()))
    }

    /// « vendredi 20 novembre ».
    public var dateText: String {
        overview.day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(PulseLocale.current))
    }

    /// Relit les compléments du jour. Une lecture qui échoue garde l'affichage précédent et le dit.
    /// `announcesFailure` dit l'erreur à VoiceOver : seul l'écran Compléments, qui l'affiche, le demande. La carte de l'accueil et les
    /// relectures qui suivent une écriture restent muettes (l'écriture dit déjà son erreur).
    public func load(announcesFailure: Bool = false) async {
        do {
            overview = try await environment.service.overview()
            errorMessage = nil
        } catch {
            fail(String(localized: "Pulse n'a pas pu lire tes compléments.", bundle: .module), announces: announcesFailure)
        }
        hasLoaded = true
    }

    /// Coche ou décoche le complément pour aujourd'hui.
    public func toggle(_ item: SupplementDueItem) async {
        let id = item.supplement.id
        guard toggling.insert(id).inserted else { return }
        defer { toggling.remove(id) }
        do {
            if item.isTaken {
                try await environment.service.untake(supplementID: id)
            } else {
                try await environment.service.take(supplementID: id)
            }
            errorMessage = nil
        } catch {
            fail(String(localized: "Pulse n'a pas pu enregistrer ta prise.", bundle: .module))
            await load()
            return
        }
        await load()
        // L'élément du jour, à jour : le bouton qu'on vient de toucher a peut-être disparu (la prochaine prise le remplace).
        if let updated = self.item(for: id), updated.isTaken != item.isTaken {
            announce(Self.takenAnnouncement(item: updated, taken: overview.takenCount, due: overview.dueCount), false)
        }
    }

    /// L'élément du jour d'un complément, à jour.
    public func item(for id: UUID) -> SupplementDueItem? {
        overview.items.first { $0.supplement.id == id }
    }

    /// Les compléments qui existent mais ne sont pas dus aujourd'hui.
    public var notDueToday: [Supplement] {
        let due = Set(overview.items.map(\.supplement.id))
        return overview.supplements.filter { !due.contains($0.id) }
    }

    /// Les moments du jour qui ont au moins un complément, dans l'ordre.
    public var moments: [(moment: SupplementMoment, items: [SupplementDueItem])] {
        SupplementMoment.allCases.compactMap { moment in
            let items = overview.items.filter { $0.moment == moment }
            return items.isEmpty ? nil : (moment, items)
        }
    }

    // MARK: - Formulaire

    public func startNew() {
        editorError = nil
        editor = Editor(supplement: nil)
    }

    /// Le brouillon du formulaire : un nouveau complément, ou celui à modifier avec son réglage « Suivre mes nuits ».
    public func draft(for supplement: Supplement?) -> SupplementDraft {
        guard let supplement else { return SupplementDraft() }
        return SupplementDraft(supplement, followsNights: overview.followingNights.contains(supplement.id))
    }

    /// La ligne sous « Suivre mes nuits » : l'heure habituelle et celle du rappel, ou pourquoi l'heure fixe s'applique.
    public var followNightsNote: String {
        guard let habitual = overview.habitualBedtimeMinutes else {
            return String(localized: "Moins de 5 nuits dans Apple Santé ces 14 derniers jours : Pulse garde l'heure ci-dessous.",
                          bundle: .module)
        }
        let asleep = SupplementText.time(minutes: habitual)
        let reminder = SupplementText.time(minutes: HabitualBedtime.reminderMinutes(habitual: habitual))
        if HabitualBedtime.isCapped(habitual: habitual) {
            return String(localized: """
                Tu t'endors vers \(asleep) d'après tes nuits : prise prévue à \(reminder), au plus tard avant minuit.
                """, bundle: .module)
        }
        let lead = HabitualBedtime.leadMinutes
        return String(localized: "Tu t'endors vers \(asleep) d'après tes nuits : prise prévue \(lead) min avant, à \(reminder).",
                      bundle: .module)
    }

    public func edit(_ supplement: Supplement) {
        editorError = nil
        editor = Editor(supplement: supplement)
    }

    /// Enregistre le formulaire. La première fois, demande l'autorisation des notifications pour un rappel, et l'accès à Apple
    /// Santé pour un type. Vrai quand le complément est enregistré ; un échec garde le formulaire ouvert avec `editorError`.
    public func save(_ draft: SupplementDraft, editing existing: Supplement?) async -> Bool {
        guard problem(of: draft) == nil, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            let order = existing == nil ? try await environment.service.nextOrder() : 0
            let supplement = draft.supplement(existing: existing, order: order, now: environment.now(), weightKg: weightKg)
            if supplement.reminderEnabled {
                _ = await environment.notifications.requestAuthorization()
            }
            if supplement.healthType != nil, await environment.service.healthAccess() == .notDetermined {
                _ = await environment.service.requestHealthAccess()
            }
            try await environment.service.save(supplement, followsNights: draft.savesFollowingNights)
            errorMessage = nil
        } catch {
            let message = String(localized: "Pulse n'a pas pu enregistrer le complément.", bundle: .module)
            editorError = message
            announce(message, true)
            return false
        }
        editorError = nil
        editor = nil
        await load()
        return true
    }

    // MARK: - Dose selon le poids (#182)

    /// Le poids des calculs, en kilos ; `nil` sans poids connu.
    public var weightKg: Double? { overview.weightKg }

    /// Ce qui manque au formulaire pour être enregistré, avec le poids du jour.
    public func problem(of draft: SupplementDraft) -> String? {
        draft.problem(weightKg: weightKg)
    }

    /// Une pesée peut être ajoutée depuis le formulaire.
    public var canAddWeight: Bool { environment.body != nil }

    /// Enregistre une pesée manuelle, maintenant, comme l'écran Poids (le profil suit), puis relit le poids et replanifie les
    /// rappels. Faux avec un poids refusé (hors de 20 à 400 kg) ou une écriture ratée, et `weighInError` le dit.
    public func addWeight(kilograms: Double) async -> Bool {
        guard let body = environment.body else { return false }
        guard BodyService.weightRange.contains(kilograms) else {
            weighInError = Self.invalidWeightMessage
            announce(Self.invalidWeightMessage, true)
            return false
        }
        do {
            try await body.addManual(weightKg: kilograms, date: environment.now())
        } catch {
            let message = String(localized: "Pulse n'a pas pu enregistrer ta pesée.", bundle: .module)
            weighInError = message
            announce(message, true)
            return false
        }
        weighInError = nil
        await load()
        // Les rappels disent la dose : celle d'un complément selon le poids vient de changer.
        await environment.service.rescheduleReminders()
        return true
    }

    /// La feuille de pesée se ferme : son message part avec elle.
    public func clearWeighInError() {
        weighInError = nil
    }

    /// « Entre un poids entre 20 et 400 kilos. », « … entre 45 et 881 livres. » : les bornes de l'écran Poids, dans l'unité de
    /// l'app, arrondies vers l'intérieur en livres.
    static var invalidWeightMessage: String {
        let units = PulseUnits.current
        let range = BodyService.weightRange
        let low = units.weightUnit == .kg ? range.lowerBound : units.displayedWeight(kilograms: range.lowerBound).rounded(.up)
        let high = units.weightUnit == .kg ? range.upperBound : units.displayedWeight(kilograms: range.upperBound).rounded(.down)
        let lowText = units.displayedWeightNumber(low, maxFractionDigits: 0)
        let highText = units.displayedWeightNumber(high, maxFractionDigits: 0)
        let name = PulseSpoken.weightUnitName(units: units)
        return String(localized: "Entre un poids entre \(lowText) et \(highText) \(name).", bundle: .module)
    }

    /// Archive le complément : il quitte la liste et ses rappels, ses prises restent dans l'export.
    public func archive(_ supplement: Supplement) async {
        do {
            try await environment.service.archive(id: supplement.id)
            errorMessage = nil
            announce(Self.archivedAnnouncement(supplement.name), false)
        } catch {
            fail(String(localized: "Pulse n'a pas pu archiver le complément.", bundle: .module))
        }
        editor = nil
        await load()
    }

    /// Remet un complément archivé dans la liste. Avec un rappel, demande l'autorisation des notifications comme à la création
    /// (sans effet si elle a déjà été donnée ou refusée) ; le service replanifie les rappels.
    public func unarchive(_ supplement: Supplement) async {
        do {
            if supplement.reminderEnabled {
                _ = await environment.notifications.requestAuthorization()
            }
            try await environment.service.unarchive(id: supplement.id)
            errorMessage = nil
            announce(Self.unarchivedAnnouncement(supplement.name), false)
        } catch {
            fail(String(localized: "Pulse n'a pas pu désarchiver le complément.", bundle: .module))
        }
        await load()
    }

    /// Affiche l'erreur et l'annonce, chaque fois : la même erreur deux fois de suite est dite deux fois.
    private func fail(_ message: String, announces: Bool = true) {
        errorMessage = message
        if announces { announce(message, true) }
    }

    // MARK: - Textes

    /// « 2 sur 5 ».
    public var countText: String {
        String(localized: "\(overview.takenCount) sur \(overview.dueCount)", bundle: .module)
    }

    /// « 1 000 UI · 8:00 », la dose et l'heure prévue.
    public static func detail(_ item: SupplementDueItem) -> String {
        "\(SupplementText.dose(of: item.supplement)) · \(SupplementText.planned(item))"
    }

    /// « 1 000 unités internationales, à 8 heures » : la dose et l'heure prévue, dites.
    public static func detailSpoken(_ item: SupplementDueItem) -> String {
        let dose = SupplementLabels.doseSpoken(item.supplement.dose, unit: item.supplement.unit)
        return "\(dose), \(SupplementLabels.plannedSpoken(item))"
    }

    /// « Vitamine D3, 1 000 unités internationales, Jours d'entraînement » : la ligne d'un complément pas prévu aujourd'hui.
    static func notDueRowSpoken(_ supplement: Supplement, days: String) -> String {
        "\(supplement.name), \(notDueSpoken(supplement, days: days))"
    }

    /// « Prochaine prise, Vitamine D3, 1 000 unités internationales, à 8 heures ».
    static func nextIntakeSpoken(_ item: SupplementDueItem) -> String {
        String(localized: "Prochaine prise, \(item.supplement.name), \(detailSpoken(item))", bundle: .module)
    }

    /// « 1 000 unités internationales, Jours d'entraînement » : un complément pas prévu aujourd'hui.
    public static func notDueSpoken(_ supplement: Supplement, days: String) -> String {
        "\(SupplementLabels.doseSpoken(supplement.dose, unit: supplement.unit)), \(days)"
    }

    /// « Pris » ou « Pas pris » : la valeur de la coche d'un complément.
    static func takenValue(_ isTaken: Bool) -> String {
        isTaken ? String(localized: "Pris", bundle: .module) : String(localized: "Pas pris", bundle: .module)
    }

    /// « Vitamine D3, 1 000 unités internationales, à 8 heures, pris » : la ligne d'un complément, son état avec.
    /// Le stock bas dit ce qui reste, et le conseil écrit sous la ligne se lit en entier, même coupé à l'écran.
    static func rowSpoken(_ item: SupplementDueItem, advice: SupplementAdvice? = nil) -> String {
        var parts = [item.supplement.name, detailSpoken(item), takenValue(item.isTaken).lowercased()]
        if let remaining = lowStockText(item.supplement) {
            parts.append(String(localized: "stock bas", bundle: .module))
            parts.append(remaining)
        }
        let row = parts.joined(separator: ", ")
        guard let advice else { return row }
        return "\(row). \(advice.text)"
    }

    /// « 2 sur 5 pris ».
    static func summarySpoken(taken: Int, due: Int) -> String {
        String(localized: "\(PulseSpoken.outOf(taken, due)) pris", bundle: .module)
    }

    /// « Vitamine D3 pris. 3 sur 5 pris. » ; décochée, « Vitamine D3, pas pris. 2 sur 5 pris. ». `item` est l'élément après la
    /// touche, `taken` et `due` les comptes du jour après elle.
    static func takenAnnouncement(item: SupplementDueItem, taken: Int, due: Int) -> String {
        let name = item.supplement.name
        let count = summarySpoken(taken: taken, due: due)
        guard item.isTaken else { return String(localized: "\(name), pas pris. \(count).", bundle: .module) }
        let sentence = String(localized: "\(name) pris. \(count).", bundle: .module)
        guard due > 0, taken == due else { return sentence }
        return "\(sentence) \(String(localized: "Tout est pris pour aujourd'hui.", bundle: .module))"
    }

    /// « Whey archivé. »
    static func archivedAnnouncement(_ name: String) -> String {
        String(localized: "\(name) archivé.", bundle: .module)
    }

    /// « Whey de retour dans tes compléments. »
    static func unarchivedAnnouncement(_ name: String) -> String {
        String(localized: "\(name) de retour dans tes compléments.", bundle: .module)
    }

    /// « 85 pour cent », ou « pas encore de jour prévu » : la régularité dite.
    static func rateSpoken(_ regularity: SupplementRegularity?) -> String {
        guard let rate = regularity?.rate else { return String(localized: "pas encore de jour prévu", bundle: .module) }
        return String(localized: "\(Int((rate * 100).rounded())) pour cent", bundle: .module)
    }

    /// « 85 % », ou « — » sans jour dû.
    public static func rateText(_ regularity: SupplementRegularity?) -> String {
        guard let rate = regularity?.rate else { return "—" }
        return (rate).formatted(.percent.precision(.fractionLength(0)).locale(PulseLocale.current))
    }

    /// « 38 doses ».
    public static func stockText(_ stock: Double) -> String {
        let value = SupplementText.number(stock)
        return stock == 1 ? String(localized: "1 dose", bundle: .module) : String(localized: "\(value) doses", bundle: .module)
    }
}
