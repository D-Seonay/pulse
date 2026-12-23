import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The texts of a set row, as pure functions to test them: load column, type badge, VoiceOver label.
extension LiveSetRow {
    /// The title of the load column: « kg », « +kg » (added weight) or « −kg » (assistance); « lb », « +lb »,
    /// « −lb » in pounds.
    nonisolated static func weightColumnTitle(for loadKind: LoadKind, units: PulseUnits = .current) -> String {
        let symbol = units.weightSymbol
        return switch loadKind {
        case .external: symbol
        case .bodyweight: String(localized: "+\(symbol)", bundle: .module)
        case .assisted: String(localized: "\u{2212}\(symbol)", bundle: .module)
        }
    }

    /// The column's load, in the displayed unit: « 62,5 », « 135 ». With no value, a dash for an external load and
    /// « 0 » for added weight or assistance.
    nonisolated static func weightText(_ weightKg: Double?, loadKind: LoadKind, units: PulseUnits = .current) -> String {
        if let weightKg { return units.weightNumber(weightKg, maxFractionDigits: 2) }
        return loadKind == .external ? "\u{2013}" : "0"
    }

    /// The number badge: the position for a normal set, « É », « D » or « X » otherwise; « W », « D » and « F » in English
    /// (#267). A single letter: the badge is 30 points wide.
    nonisolated static func badge(for type: SetType, index: Int) -> String {
        switch type {
        case .working: "\(index + 1)"
        case .warmup:
            String(localized: "É", bundle: .module,
                   comment: "Pastille d'une série d'échauffement, une seule lettre : l'initiale de « échauffement » (warm-up)")
        case .drop:
            String(localized: "D", bundle: .module,
                   comment: "Pastille d'une série dégressive, une seule lettre : l'initiale de « dégressive » (drop set)")
        case .failure:
            String(localized: "X", bundle: .module,
                   comment: "Pastille d'une série à l'échec, une seule lettre (failure)")
        }
    }

    /// True while the value is the one Pulse proposed (accent color): a modified set only loses the accent on the value
    /// it changed.
    nonisolated static func isProposed(_ kind: KeypadField.Kind, in set: LiveSet) -> Bool {
        // Distance is never proposed: once typed, it is the user's own.
        if kind == .distance { return false }
        guard set.isEdited else { return true }
        return switch kind {
        case .weight: set.weightKg == set.proposed.weightKg
        case .reps: set.reps == set.proposed.reps
        case .duration: set.durationSeconds == set.proposed.durationSeconds
        case .distance: false
        }
    }

    /// Rows go onto two lines from `xLarge`: beyond that, the columns that follow the text leave no room for the previous
    /// one.
    nonisolated static func usesStackedLayout(_ size: DynamicTypeSize) -> Bool {
        size >= .xLarge
    }

    /// What VoiceOver says for the value cell: « Durée » (in minutes and seconds) or « Répétitions ».
    nonisolated static func valueLabel(tracksDuration: Bool) -> String {
        tracksDuration ? String(localized: "Durée", bundle: .module) : String(localized: "Répétitions", bundle: .module)
    }

    /// The visible title of a cell when the row goes onto two lines: « Charge (kg) », « Rép. » (the cell is narrow,
    /// VoiceOver says « Répétitions »), « Durée »; « Charge (lb) » in pounds.
    nonisolated static func cellTitle(for kind: KeypadField.Kind, loadKind: LoadKind, units: PulseUnits = .current) -> String {
        let symbol = units.weightSymbol
        return switch kind {
        case .weight:
            switch loadKind {
            case .external: String(localized: "Charge (\(symbol))", bundle: .module)
            case .bodyweight: String(localized: "Lest (\(symbol))", bundle: .module)
            case .assisted: String(localized: "Assistance (\(symbol))", bundle: .module)
            }
        case .reps: String(localized: "Rép.", bundle: .module)
        case .duration: String(localized: "Durée", bundle: .module)
        case .distance: String(localized: "Distance (\(units.distanceSymbol))", bundle: .module)
        }
    }

    // MARK: VoiceOver

    /// The spoken name of the distance cell: « Distance en kilomètres », « Distance en miles ».
    nonisolated static func distanceSpokenTitle(units: PulseUnits = .current) -> String {
        units.distanceUnit == .km ? String(localized: "Distance en kilomètres", bundle: .module)
            : String(localized: "Distance en miles", bundle: .module)
    }

    /// The spoken name of the load cell: « Charge en kilos », « Lest en kilos », « Assistance en kilos »; « Charge en
    /// livres » in pounds.
    nonisolated static func weightSpokenTitle(for loadKind: LoadKind, units: PulseUnits = .current) -> String {
        let unit = PulseSpoken.weightUnitName(units: units)
        return switch loadKind {
        case .external: String(localized: "Charge en \(unit)", bundle: .module)
        case .bodyweight: String(localized: "Lest en \(unit)", bundle: .module)
        case .assisted: String(localized: "Assistance en \(unit)", bundle: .module)
        }
    }

    /// The spoken value of a cell: « 62,5, proposé », « 62,5 », « vide ».
    nonisolated static func cellSpokenValue(text: String, isEmpty: Bool, isProposed: Bool) -> String {
        if isEmpty { return String(localized: "vide", bundle: .module) }
        return isProposed ? String(localized: "\(text), proposé", bundle: .module) : text
    }

    /// The previous one said in words: « Précédent : 70 kilos, 5 répétitions ». A session saved before M8 only has the
    /// visible text, read as is.
    nonisolated static func previousSpokenText(for set: LiveSet) -> String {
        if let spoken = set.previousSpoken { return String(localized: "Précédent : \(spoken)", bundle: .module) }
        if let previous = set.previous { return String(localized: "Précédent \(previous)", bundle: .module) }
        return String(localized: "Pas de série précédente", bundle: .module)
    }

    /// The checkmark: « Série 2 », « Série 1, échauffement ». The values are said by the cells.
    nonisolated static func checkSpokenLabel(index: Int, type: SetType) -> String {
        let title = String(localized: "Série \(index + 1)", bundle: .module)
        guard let type = typeName(type) else { return title }
        return String(localized: "\(title), \(type)", bundle: .module)
    }

    nonisolated static func checkSpokenValue(isDone: Bool) -> String {
        isDone ? String(localized: "validée", bundle: .module) : String(localized: "non validée", bundle: .module)
    }

    /// « 70 kilos, 5 répétitions », « lest de 10 kilos, 8 répétitions », « 45 secondes »: the values of a set, without the
    /// missing ones; `nil` with no value at all.
    nonisolated static func plannedSpokenText(for set: LiveSet, loadKind: LoadKind, tracksDuration: Bool) -> String? {
        let values = spokenValues(of: set, loadKind: loadKind, tracksDuration: tracksDuration).filter { !$0.isMissing }
        guard !values.isEmpty else { return nil }
        return values.map(\.text).joined(separator: ", ")
    }

    /// « Série 2, proposé 70 kilos, 5 répétitions, non validée ». `index` is the set's position in the exercise, starting from 0.
    /// « proposé » comes before the first value as long as the set has been neither modified nor validated. A validated set that
    /// reaches the day's goal ends with « objectif atteint », one that reaches the long-term goal with
    /// « objectif à long terme atteint ».
    nonisolated static func accessibilityText(for set: LiveSet, index: Int, loadKind: LoadKind, tracksDuration: Bool = false,
                                              reachesGoal: Bool = false, reachesLongTermGoal: Bool = false) -> String {
        var parts = [String(localized: "Série \(index + 1)", bundle: .module)]
        if let type = typeName(set.setType) { parts.append(type) }
        var values = spokenValues(of: set, loadKind: loadKind, tracksDuration: tracksDuration)
        if !set.isEdited, set.completedAt == nil, let first = values.firstIndex(where: { !$0.isMissing }) {
            values[first].text = String(localized: "proposé \(values[first].text)", bundle: .module)
        }
        parts += values.map(\.text)
        if let rpe = set.rpe {
            parts.append(String(localized: "RPE \(PulseFormat.decimal(rpe, maxFractionDigits: 1))", bundle: .module))
        }
        parts.append(set.completedAt == nil ? String(localized: "non validée", bundle: .module)
                        : String(localized: "validée", bundle: .module))
        if reachesGoal { parts.append(String(localized: "objectif atteint", bundle: .module)) }
        if reachesLongTermGoal { parts.append(String(localized: "objectif à long terme atteint", bundle: .module)) }
        return parts.joined(separator: ", ")
    }

    /// The spoken name of a set type; `nil` for a normal set.
    nonisolated static func typeName(_ type: SetType) -> String? {
        switch type {
        case .working: nil
        case .warmup: String(localized: "échauffement", bundle: .module)
        case .drop: String(localized: "dégressive", bundle: .module)
        case .failure: String(localized: "à l'échec", bundle: .module)
        }
    }

    private struct SpokenValue {
        var text: String
        var isMissing = false
    }

    private nonisolated static func spokenValues(of set: LiveSet, loadKind: LoadKind, tracksDuration: Bool) -> [SpokenValue] {
        var values: [SpokenValue] = []
        let weightKg = set.weightKg ?? 0
        switch loadKind {
        case .external:
            if let weight = set.weightKg {
                values.append(SpokenValue(text: kilos(weight)))
            } else {
                values.append(SpokenValue(text: String(localized: "charge à saisir", bundle: .module), isMissing: true))
            }
        case .bodyweight where weightKg > 0:
            values.append(SpokenValue(text: String(localized: "lest de \(kilos(weightKg))", bundle: .module)))
        case .assisted where weightKg > 0:
            values.append(SpokenValue(text: String(localized: "assistance de \(kilos(weightKg))", bundle: .module)))
        case .bodyweight, .assisted:
            break
        }
        if tracksDuration {
            values.append(set.durationSeconds.map { SpokenValue(text: seconds($0)) }
                ?? SpokenValue(text: String(localized: "durée à saisir", bundle: .module), isMissing: true))
            if let meters = set.distanceMeters { values.append(SpokenValue(text: PulseSpoken.kilometres(meters / 1_000))) }
        } else {
            values.append(set.reps.map { SpokenValue(text: PulseSpoken.repetitions($0)) }
                ?? SpokenValue(text: String(localized: "répétitions à saisir", bundle: .module), isMissing: true))
        }
        return values
    }

    /// « 1 kilo », « 1,5 kilo »: the plural starts at 2. The value is in kilos and is said in the app's unit (« livres »).
    nonisolated static func kilos(_ value: Double) -> String {
        PulseSpoken.kilos(value)
    }

    nonisolated static func seconds(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "seconde", bundle: .module),
                          plural: String(localized: "secondes", bundle: .module))
    }

    /// The hint of the number menu: it changes the set's type and deletes it. It is the VoiceOver equivalent of the swipe
    /// to the left (issue #100).
    nonisolated static var typeMenuHint: String {
        String(localized: "Change le type de la série, ou la supprime", bundle: .module)
    }
}
