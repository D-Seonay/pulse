import Foundation
import Observation
import PulseDesignSystem
import PulseDomain
import PulseServices

/// The state of today's supplements (spec M5 §10), shared by the Supplements screen, the Today tab card and the recap
/// card: checking on one side shows on the other. All writes go through `SupplementService`.
@MainActor
@Observable
public final class SupplementsModel {
    /// The open form: a new supplement, or the one being edited.
    public struct Editor: Identifiable, Equatable {
        public let id = UUID()
        public var supplement: Supplement?
    }

    public private(set) var overview: SupplementOverview
    public private(set) var errorMessage: String?
    /// The error of the open form (a failed save), shown in the form rather than behind it.
    public private(set) var editorError: String?
    public private(set) var isSaving = false
    /// The error of the weigh-in entered from the form (#182), shown in its sheet.
    public private(set) var weighInError: String?
    /// True after the first read: before that, the Today tab card shows no empty state.
    public private(set) var hasLoaded = false
    /// The error of the « Prise passée » sheet (a refused intake), shown in the sheet.
    public internal(set) var pastIntakeError: String?
    /// Goes up at each intake noted afterwards or deleted from the detail screen: its history is read again, even when
    /// today's overview stays the same (a day that was not due).
    public internal(set) var intakeEdits = 0
    public var editor: Editor?

    @ObservationIgnored let environment: SupplementsEnvironment
    /// Speaks a sentence to VoiceOver (an intake, an archiving, an error); tests replace it. The model is shared by the screen,
    /// the Today tab card and the recap: the announcement goes out only once, from here.
    @ObservationIgnored var announce: @MainActor (_ text: String, _ isError: Bool) -> Void = { text, isError in
        PulseAnnouncement.post(text, isError: isError)
    }
    /// The supplements being written: a second tap on the same checkmark waits for the first.
    @ObservationIgnored private var toggling: Set<UUID> = []

    public init(environment: SupplementsEnvironment) {
        self.environment = environment
        overview = .empty(day: environment.calendar.startOfDay(for: environment.now()))
    }

    /// « vendredi 20 novembre ».
    public var dateText: String {
        overview.day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(PulseLocale.current))
    }

    /// Reads today's supplements again. A read that fails keeps the previous display and says so.
    /// `announcesFailure` speaks the error to VoiceOver: only the Supplements screen, which shows it, asks for it. The Today tab
    /// card and the reads that follow a write stay silent (the write already speaks its error).
    public func load(announcesFailure: Bool = false) async {
        do {
            overview = try await environment.service.overview()
            errorMessage = nil
        } catch {
            fail(String(localized: "Pulse n'a pas pu lire tes compléments.", bundle: .module), announces: announcesFailure)
        }
        hasLoaded = true
    }

    /// Checks or unchecks the supplement for today.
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
        // Today's item, up to date: the button just tapped may be gone (the next intake replaces it).
        if let updated = self.item(for: id), updated.isTaken != item.isTaken {
            announce(Self.takenAnnouncement(item: updated, taken: overview.takenCount, due: overview.dueCount), false)
        }
    }

    /// A supplement's item for today, up to date.
    public func item(for id: UUID) -> SupplementDueItem? {
        overview.items.first { $0.supplement.id == id }
    }

    /// The supplements that exist but are not due today.
    public var notDueToday: [Supplement] {
        let due = Set(overview.items.map(\.supplement.id))
        return overview.supplements.filter { !due.contains($0.id) }
    }

    /// The moments of the day that have at least one supplement, in order.
    public var moments: [(moment: SupplementMoment, items: [SupplementDueItem])] {
        SupplementMoment.allCases.compactMap { moment in
            let items = overview.items.filter { $0.moment == moment }
            return items.isEmpty ? nil : (moment, items)
        }
    }

    // MARK: - Form

    public func startNew() {
        editorError = nil
        editor = Editor(supplement: nil)
    }

    /// The form draft: a new supplement, or the one to edit with its « Suivre mes nuits » setting.
    public func draft(for supplement: Supplement?) -> SupplementDraft {
        guard let supplement else { return SupplementDraft() }
        return SupplementDraft(supplement, followsNights: overview.followingNights.contains(supplement.id))
    }

    /// The line under « Suivre mes nuits »: the usual time and the reminder time, or why the fixed time applies.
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

    /// Saves the form. The first time, asks for notification authorization for a reminder, and Apple Health access for a type.
    /// True when the supplement is saved; a failure keeps the form open with `editorError`.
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

    // MARK: - Weight-based dose (#182)

    /// The weight used for calculations, in kilograms; `nil` without a known weight.
    public var weightKg: Double? { overview.weightKg }

    /// What the form lacks to be saved, with today's weight.
    public func problem(of draft: SupplementDraft) -> String? {
        draft.problem(weightKg: weightKg)
    }

    /// A weigh-in can be added from the form.
    public var canAddWeight: Bool { environment.body != nil }

    /// Saves a manual weigh-in, now, like the Weight screen (the profile follows), then reads the weight again and reschedules
    /// the reminders. False with a rejected weight (outside 20 to 400 kg) or a failed write, and `weighInError` says so.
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
        // The reminders state the dose: that of a weight-based supplement just changed.
        await environment.service.rescheduleReminders()
        return true
    }

    /// The weigh-in sheet closes: its message goes with it.
    public func clearWeighInError() {
        weighInError = nil
    }

    /// « Entre un poids entre 20 et 400 kilos. », « … entre 45 et 881 livres. »: the bounds of the Weight screen, in the unit of
    /// the app, rounded inward in pounds.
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

    /// Archives the supplement: it leaves the list and its reminders, its intakes stay in the export.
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

    /// Puts an archived supplement back in the list. With a reminder, asks for notification authorization as at creation (no
    /// effect if it was already granted or denied); the service reschedules the reminders.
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

    /// Shows the error and announces it, every time: the same error twice in a row is spoken twice.
    func fail(_ message: String, announces: Bool = true) {
        errorMessage = message
        if announces { announce(message, true) }
    }

    // MARK: - Texts

    /// « 2 sur 5 ».
    public var countText: String {
        String(localized: "\(overview.takenCount) sur \(overview.dueCount)", bundle: .module)
    }

    /// « 1 000 UI · 8:00 », the dose and the planned time.
    public static func detail(_ item: SupplementDueItem) -> String {
        "\(SupplementText.dose(of: item.supplement)) · \(SupplementText.planned(item))"
    }

    /// « 1 000 unités internationales, à 8 heures »: the dose and the planned time, spoken.
    public static func detailSpoken(_ item: SupplementDueItem) -> String {
        let dose = SupplementLabels.doseSpoken(item.supplement.dose, unit: item.supplement.unit)
        return "\(dose), \(SupplementLabels.plannedSpoken(item))"
    }

    /// « Vitamine D3, 1 000 unités internationales, Jours d'entraînement »: the row of a supplement not due today.
    static func notDueRowSpoken(_ supplement: Supplement, days: String) -> String {
        "\(supplement.name), \(notDueSpoken(supplement, days: days))"
    }

    /// « Prochaine prise, Vitamine D3, 1 000 unités internationales, à 8 heures ».
    static func nextIntakeSpoken(_ item: SupplementDueItem) -> String {
        String(localized: "Prochaine prise, \(item.supplement.name), \(detailSpoken(item))", bundle: .module)
    }

    /// « 1 000 unités internationales, Jours d'entraînement »: a supplement not due today.
    public static func notDueSpoken(_ supplement: Supplement, days: String) -> String {
        "\(SupplementLabels.doseSpoken(supplement.dose, unit: supplement.unit)), \(days)"
    }

    /// « Pris » or « Pas pris »: the value of a supplement's checkmark.
    static func takenValue(_ isTaken: Bool) -> String {
        isTaken ? String(localized: "Pris", bundle: .module) : String(localized: "Pas pris", bundle: .module)
    }

    /// « Vitamine D3, 1 000 unités internationales, à 8 heures, pris »: a supplement's row, its state included.
    /// Low stock says what remains, and the advice written under the row is read in full, even if cut off on screen.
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

    /// « Vitamine D3 pris. 3 sur 5 pris. »; unchecked, « Vitamine D3, pas pris. 2 sur 5 pris. ». `item` is the item after the
    /// tap, `taken` and `due` are today's counts after it.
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

    /// « 85 pour cent », or « pas encore de jour prévu »: the regularity, spoken.
    static func rateSpoken(_ regularity: SupplementRegularity?) -> String {
        guard let rate = regularity?.rate else { return String(localized: "pas encore de jour prévu", bundle: .module) }
        return String(localized: "\(Int((rate * 100).rounded())) pour cent", bundle: .module)
    }

    /// « 85 % », or « — » with no day due.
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
