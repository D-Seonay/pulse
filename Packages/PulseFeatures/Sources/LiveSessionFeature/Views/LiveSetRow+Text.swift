import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Les textes d'une ligne de série, en fonctions pures pour les tester : colonne de charge, pastille du type, étiquette VoiceOver.
extension LiveSetRow {
    /// Le titre de la colonne de charge : « kg », « +kg » (lest du poids du corps) ou « −kg » (assistance) ; « lb », « +lb »,
    /// « −lb » en livres.
    nonisolated static func weightColumnTitle(for loadKind: LoadKind, units: PulseUnits = .current) -> String {
        let symbol = units.weightSymbol
        return switch loadKind {
        case .external: symbol
        case .bodyweight: String(localized: "+\(symbol)", bundle: .module)
        case .assisted: String(localized: "\u{2212}\(symbol)", bundle: .module)
        }
    }

    /// La charge de la colonne, dans l'unité affichée : « 62,5 », « 135 ». Sans valeur, un tiret pour une charge externe et
    /// « 0 » pour le lest ou l'assistance.
    nonisolated static func weightText(_ weightKg: Double?, loadKind: LoadKind, units: PulseUnits = .current) -> String {
        if let weightKg { return units.weightNumber(weightKg, maxFractionDigits: 2) }
        return loadKind == .external ? "\u{2013}" : "0"
    }

    /// La pastille du numéro : la position pour une série normale, « É », « D » ou « X » sinon ; « W », « D » et « F » en anglais
    /// (#267). Une seule lettre : la pastille fait 30 points de large.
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

    /// Vrai tant que la valeur est celle que Pulse a proposée (couleur d'accent) : une série modifiée ne perd l'accent que sur
    /// la valeur qu'elle a changée.
    nonisolated static func isProposed(_ kind: KeypadField.Kind, in set: LiveSet) -> Bool {
        // La distance n'est jamais proposée : tapée, elle est à soi.
        if kind == .distance { return false }
        guard set.isEdited else { return true }
        return switch kind {
        case .weight: set.weightKg == set.proposed.weightKg
        case .reps: set.reps == set.proposed.reps
        case .duration: set.durationSeconds == set.proposed.durationSeconds
        case .distance: false
        }
    }

    /// Les lignes passent sur deux lignes dès `xLarge` : au-delà, les colonnes qui suivent le texte ne laissent plus la place
    /// au précédent.
    nonisolated static func usesStackedLayout(_ size: DynamicTypeSize) -> Bool {
        size >= .xLarge
    }

    /// Ce que VoiceOver dit de la cellule de valeur : « Durée » (en minutes et secondes) ou « Répétitions ».
    nonisolated static func valueLabel(tracksDuration: Bool) -> String {
        tracksDuration ? String(localized: "Durée", bundle: .module) : String(localized: "Répétitions", bundle: .module)
    }

    /// Le titre visible d'une cellule quand la ligne passe sur deux lignes : « Charge (kg) », « Rép. » (la cellule est étroite,
    /// VoiceOver dit « Répétitions »), « Durée » ; « Charge (lb) » en livres.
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

    /// Le nom parlé de la cellule de distance : « Distance en kilomètres », « Distance en miles ».
    nonisolated static func distanceSpokenTitle(units: PulseUnits = .current) -> String {
        units.distanceUnit == .km ? String(localized: "Distance en kilomètres", bundle: .module)
            : String(localized: "Distance en miles", bundle: .module)
    }

    /// Le nom parlé de la cellule de charge : « Charge en kilos », « Lest en kilos », « Assistance en kilos » ; « Charge en
    /// livres » en livres.
    nonisolated static func weightSpokenTitle(for loadKind: LoadKind, units: PulseUnits = .current) -> String {
        let unit = PulseSpoken.weightUnitName(units: units)
        return switch loadKind {
        case .external: String(localized: "Charge en \(unit)", bundle: .module)
        case .bodyweight: String(localized: "Lest en \(unit)", bundle: .module)
        case .assisted: String(localized: "Assistance en \(unit)", bundle: .module)
        }
    }

    /// La valeur parlée d'une cellule : « 62,5, proposé », « 62,5 », « vide ».
    nonisolated static func cellSpokenValue(text: String, isEmpty: Bool, isProposed: Bool) -> String {
        if isEmpty { return String(localized: "vide", bundle: .module) }
        return isProposed ? String(localized: "\(text), proposé", bundle: .module) : text
    }

    /// Le précédent dit en mots : « Précédent : 70 kilos, 5 répétitions ». Une séance enregistrée avant M8 n'a que le texte
    /// visible, lu tel quel.
    nonisolated static func previousSpokenText(for set: LiveSet) -> String {
        if let spoken = set.previousSpoken { return String(localized: "Précédent : \(spoken)", bundle: .module) }
        if let previous = set.previous { return String(localized: "Précédent \(previous)", bundle: .module) }
        return String(localized: "Pas de série précédente", bundle: .module)
    }

    /// La coche : « Série 2 », « Série 1, échauffement ». Les valeurs sont dites par les cellules.
    nonisolated static func checkSpokenLabel(index: Int, type: SetType) -> String {
        let title = String(localized: "Série \(index + 1)", bundle: .module)
        guard let type = typeName(type) else { return title }
        return String(localized: "\(title), \(type)", bundle: .module)
    }

    nonisolated static func checkSpokenValue(isDone: Bool) -> String {
        isDone ? String(localized: "validée", bundle: .module) : String(localized: "non validée", bundle: .module)
    }

    /// « 70 kilos, 5 répétitions », « lest de 10 kilos, 8 répétitions », « 45 secondes » : les valeurs d'une série, sans celles
    /// qui manquent ; `nil` sans aucune valeur.
    nonisolated static func plannedSpokenText(for set: LiveSet, loadKind: LoadKind, tracksDuration: Bool) -> String? {
        let values = spokenValues(of: set, loadKind: loadKind, tracksDuration: tracksDuration).filter { !$0.isMissing }
        guard !values.isEmpty else { return nil }
        return values.map(\.text).joined(separator: ", ")
    }

    /// « Série 2, proposé 70 kilos, 5 répétitions, non validée ». `index` est la position de la série dans l'exercice, à partir
    /// de 0. « proposé » précède la première valeur tant que la série n'a ni été modifiée ni validée. Une série validée qui
    /// atteint son objectif du jour finit par « objectif atteint », celle qui atteint l'objectif à long terme par « objectif à
    /// long terme atteint ».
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

    /// Le nom parlé d'un type de série ; `nil` pour une série normale.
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

    /// « 1 kilo », « 1,5 kilo » : le pluriel commence à 2. La valeur est en kilos et se dit dans l'unité de l'app (« livres »).
    nonisolated static func kilos(_ value: Double) -> String {
        PulseSpoken.kilos(value)
    }

    nonisolated static func seconds(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "seconde", bundle: .module),
                          plural: String(localized: "secondes", bundle: .module))
    }

    /// L'indice du menu du numéro : il change le type de la série et la supprime. C'est l'équivalent VoiceOver du balayage
    /// vers la gauche (issue #100).
    nonisolated static var typeMenuHint: String {
        String(localized: "Change le type de la série, ou la supprime", bundle: .module)
    }
}
