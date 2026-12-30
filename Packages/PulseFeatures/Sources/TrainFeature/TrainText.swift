import Foundation
import PulseContent
import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine

/// The Train tab texts that are spoken and counted: plurals (shown and read), sets spoken in words, routine and routine exercise
/// summaries. Pure functions, so they can be tested; nothing is composed in a view.
/// The visible text keeps its signs (« × », « · », « ~ »); its spoken variant has none.
enum TrainText {
    // MARK: - Plurals

    /// « 0 exercice », « 1 exercice », « 5 exercices »: singular up to 1.
    static func exercises(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "exercice", bundle: .module),
                          plural: String(localized: "exercices", bundle: .module))
    }

    /// « 1 étape », « 16 étapes »: the steps of a mixed day.
    static func steps(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "étape", bundle: .module),
                          plural: String(localized: "étapes", bundle: .module))
    }

    /// « 1 série », « 12 séries ».
    static func sets(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "série", bundle: .module),
                          plural: String(localized: "séries", bundle: .module))
    }

    /// « 1 séance », « 42 séances ».
    static func sessions(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "séance", bundle: .module),
                          plural: String(localized: "séances", bundle: .module))
    }

    /// « 1 routine », « 4 routines ».
    static func routines(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "routine", bundle: .module),
                          plural: String(localized: "routines", bundle: .module))
    }

    /// « 1 record », « 2 records ».
    static func records(_ count: Int) -> String {
        PulseSpoken.count(count, singular: String(localized: "record", bundle: .module),
                          plural: String(localized: "records", bundle: .module))
    }

    /// « 1 séance importée », « 42 séances importées »: the participle agrees, singular goes up to 1.
    static func importedSessions(_ count: Int) -> String {
        let number = PulseFormat.grouped(Double(count), maxFractionDigits: 0)
        return count <= 1 ? String(localized: "\(number) séance importée", bundle: .module)
            : String(localized: "\(number) séances importées", bundle: .module)
    }

    /// « Importer 1 séance », « Importer 42 séances ».
    static func importTitle(sessions count: Int) -> String {
        String(localized: "Importer \(sessions(count))", bundle: .module)
    }

    /// « 12 450 kilos »: a tonnage rounded to the kilo, spoken in full words.
    static func tonnage(_ kilograms: Double) -> String {
        PulseSpoken.kilos(kilograms.rounded())
    }

    // MARK: - Sets spoken in words

    /// « 70 kilos, 5 répétitions », « lest de 10 kilos, 8 répétitions », « assistance de 15 kilos, 8 répétitions »,
    /// « 45 secondes », « non renseignée » when nothing was entered. Reps win over duration, as on screen.
    static func spokenSet(of set: WorkoutSet, loadKind: LoadKind) -> String {
        spokenSet(weightKg: set.actualWeightKg ?? 0, reps: set.actualReps, durationSeconds: set.durationSeconds, loadKind: loadKind,
                  distanceMeters: set.distanceMeters)
    }

    static func spokenSet(weightKg: Double, reps: Int?, durationSeconds: Int?, loadKind: LoadKind,
                          distanceMeters: Double? = nil) -> String {
        guard let value = value(reps: reps, durationSeconds: durationSeconds, distanceMeters: distanceMeters) else {
            return String(localized: "non renseignée", bundle: .module)
        }
        guard let load = load(weightKg, loadKind: loadKind) else { return value.text }
        return String(localized: "\(load), \(value.text)", bundle: .module)
    }

    /// The best set: « 72,5 kilos, 5 répétitions », « assistance de 15 kilos, 8 répétitions », « 12 répétitions ».
    static func spokenBestSet(_ set: BestSet) -> String {
        let loadKind: LoadKind = set.isAssisted ? .assisted : (set.isBodyweight ? .bodyweight : .external)
        return spokenSet(weightKg: set.weightKg, reps: set.reps, durationSeconds: nil, loadKind: loadKind)
    }

    /// The sets of a session grouped by load: « 70 kilos, 2 séries de 5 répétitions », « 60 kilos, 8 répétitions, puis
    /// 70 kilos, 5 répétitions puis 4 répétitions », « 2 séries de 45 secondes ». A set that repeats the previous one is counted.
    static func spokenSets(_ sets: [WorkoutSet], loadKind: LoadKind) -> String {
        var groups: [(weight: Double, values: [Value])] = []
        for set in sets {
            guard let value = value(reps: set.actualReps, durationSeconds: set.durationSeconds,
                                    distanceMeters: set.distanceMeters) else { continue }
            let weight = set.actualWeightKg ?? 0
            if let last = groups.last, last.weight == weight {
                groups[groups.count - 1].values.append(value)
            } else {
                groups.append((weight, [value]))
            }
        }
        guard !groups.isEmpty else { return String(localized: "non renseignée", bundle: .module) }
        let texts = groups.map { group -> String in
            let values = runs(of: group.values).joined(separator: String(localized: " puis ", bundle: .module))
            guard let load = load(group.weight, loadKind: loadKind) else { return values }
            return String(localized: "\(load), \(values)", bundle: .module)
        }
        return texts.joined(separator: String(localized: ", puis ", bundle: .module))
    }

    /// One set from a session detail: « 80 kilos, 5 répétitions, échauffement, RPE 8, record ».
    static func sessionSetSpoken(_ line: SessionSetLine) -> String {
        var parts = [line.spokenText]
        switch line.type {
        case .working: break
        case .warmup: parts.append(String(localized: "échauffement", bundle: .module))
        case .drop: parts.append(String(localized: "dégressive", bundle: .module))
        case .failure: parts.append(String(localized: "à l'échec", bundle: .module))
        }
        if let rpe = line.rpe { parts.append(String(localized: "RPE \(PulseFormat.decimal(rpe, maxFractionDigits: 1))", bundle: .module)) }
        if line.isRecord { parts.append(String(localized: "record", bundle: .module)) }
        switch line.goal {
        case .reached: parts.append(String(localized: "objectif atteint", bundle: .module))
        case .missed(_, let spokenTarget):
            parts.append(String(localized: "objectif manqué : \(spokenTarget)", bundle: .module))
        case nil: break
        }
        return parts.joined(separator: ", ")
    }

    /// A key figure card spoken in one go: « Maximum estimé sur une répétition, 80 kilos, en hausse de 2,5 kilos en 30 jours ».
    static func indicatorSpoken(title: String, value: String, detail: String?) -> String {
        [title, value, detail].compactMap(\.self).joined(separator: ", ")
    }

    /// One session of an exercise: « 26 octobre, 70 kilos, 2 séries de 5 répétitions, RPE 8, 700 kilos au total, record ».
    static func spokenHistoryLine(_ line: ExerciseHistoryLine, dateText: String) -> String {
        var parts = [dateText, line.spokenSetsText]
        if let rpe = line.maxRPE {
            parts.append(String(localized: "RPE \(PulseFormat.decimal(rpe, maxFractionDigits: 1))", bundle: .module))
        }
        if let oneRepMax = line.oneRepMaxKg {
            parts.append(String(localized: "1RM estimé \(PulseSpoken.kilos((oneRepMax * 10).rounded() / 10))", bundle: .module))
        } else {
            parts.append(String(localized: "\(tonnage(line.tonnageKg)) au total", bundle: .module))
        }
        if line.hasRecord { parts.append(String(localized: "record", bundle: .module)) }
        return parts.joined(separator: ", ")
    }

    // MARK: - Library

    /// « Barre » → « barre », « Barre EZ » → « barre EZ »: an equipment name in the middle of a line. Only the first letter goes
    /// to lowercase, and not at all when the name starts with an acronym (« EZ bar »): lowercasing it all gave « barre ez ».
    static func equipmentInLine(_ name: String) -> String {
        guard let first = name.first else { return name }
        if let second = name.dropFirst().first, second.isUppercase { return name }
        return first.lowercased() + String(name.dropFirst())
    }

    /// « Pectoraux · barre · 1RM 65 kg »: the group, the equipment in lowercase and the best 1RM if there is one.
    static func exerciseRowSubtitle(group: String, equipment: String, oneRepMax: Double?) -> String {
        var parts = [group, equipmentInLine(equipment)]
        if let oneRepMax {
            parts.append(String(localized: "1RM \(PulseUnits.current.weight(oneRepMax, maxFractionDigits: 1))", bundle: .module))
        }
        return parts.joined(separator: " · ")
    }

    /// « Pectoraux, barre, maximum estimé 65 kilos »: the same line spoken in words.
    static func exerciseRowSubtitleSpoken(group: String, equipment: String, oneRepMax: Double?) -> String {
        var parts = [group, equipmentInLine(equipment)]
        if let oneRepMax {
            parts.append(String(localized: "maximum estimé \(PulseSpoken.kilos((oneRepMax * 10).rounded() / 10))", bundle: .module))
        }
        return parts.joined(separator: ", ")
    }

    /// « Ajouter » with no choice, « Ajouter (3) » with three exercises chosen.
    static func addSelectionTitle(count: Int) -> String {
        count == 0 ? String(localized: "Ajouter", bundle: .module) : String(localized: "Ajouter (\(count))", bundle: .module)
    }

    /// « Ajouter », « Ajouter 1 exercice », « Ajouter 3 exercices ».
    static func addSelectionSpoken(count: Int) -> String {
        count == 0 ? String(localized: "Ajouter", bundle: .module) : String(localized: "Ajouter \(exercises(count))", bundle: .module)
    }

    /// The filter sheet button: « Voir 12 exercices »; with no result, « Réinitialiser les filtres » when the sheet has some
    /// to reset (`canReset`), otherwise « Fermer ».
    static func libraryResultsAction(count: Int, canReset: Bool) -> String {
        if count > 0 { return String(localized: "Voir \(exercises(count))", bundle: .module) }
        return canReset ? String(localized: "Réinitialiser les filtres", bundle: .module) : String(localized: "Fermer", bundle: .module)
    }

    // MARK: - History

    /// « 12 séries · 4 250 kg »: the working sets and the tonnage of a history session.
    static func historyVolume(_ line: HistoryLine) -> String {
        "\(sets(line.workingSets)) · \(HistoryRow.tonnage(line.tonnageKg))"
    }

    /// « Push, importée de Hevy, abandonnée, lundi 27 octobre, 1 heure 5 minutes, 12 séries, 4 250 kilos, 2 records »: a
    /// history line spoken in words. `spokenDate` is the date written out in full.
    static func historyRowSpoken(_ line: HistoryLine, spokenDate: String) -> String {
        var parts = [line.title]
        if line.isImported { parts.append(String(localized: "importée de Hevy", bundle: .module)) }
        if line.isAbandoned { parts.append(String(localized: "abandonnée", bundle: .module)) }
        parts.append(spokenDate)
        if let minutes = line.durationMinutes, minutes > 0 { parts.append(PulseSpoken.duration(seconds: minutes * 60)) }
        parts.append(sets(line.workingSets))
        parts.append(tonnage(line.tonnageKg))
        if line.recordCount > 0 { parts.append(records(line.recordCount)) }
        if let goals = goalsSpoken(line.goals) { parts.append(goals) }
        return parts.joined(separator: ", ")
    }

    // MARK: - Goals

    /// « Objectifs atteints : 4/5 exercices », « … : 1/1 exercice »; `nil` when no exercise has a goal.
    static func goals(_ tally: GoalTally) -> String? {
        guard !tally.isEmpty else { return nil }
        return PulseLocale.takesSingular(Double(tally.total))
            ? String(localized: "Objectifs atteints : \(tally.reached)/\(tally.total) exercice", bundle: .module)
            : String(localized: "Objectifs atteints : \(tally.reached)/\(tally.total) exercices", bundle: .module)
    }

    /// « objectifs atteints : 4 exercices sur 5 », « … : 1 exercice sur 2 »: singular goes up to 1.
    static func goalsSpoken(_ tally: GoalTally) -> String? {
        guard !tally.isEmpty else { return nil }
        return PulseLocale.takesSingular(Double(tally.reached))
            ? String(localized: "objectifs atteints : \(tally.reached) exercice sur \(tally.total)", bundle: .module)
            : String(localized: "objectifs atteints : \(tally.reached) exercices sur \(tally.total)", bundle: .module)
    }

    // MARK: - Hevy import

    /// « 12 séances · 80 séries »: what a Hevy name contains.
    static func mappingCounts(sessions sessionCount: Int, sets setCount: Int) -> String {
        String(localized: "\(sessions(sessionCount)) · \(sets(setCount))", bundle: .module)
    }

    /// « Développé couché, 12 séances, 80 séries. Choix : Développé couché, à vérifier ».
    static func mappingRowSpoken(name: String, sessions sessionCount: Int, sets setCount: Int, choice: String,
                                 needsReview: Bool) -> String {
        let counts = [sessions(sessionCount), sets(setCount)].joined(separator: ", ")
        let review = needsReview ? String(localized: ", à vérifier", bundle: .module) : ""
        return String(localized: "\(name), \(counts). Choix : \(choice)\(review)", bundle: .module)
    }

    // MARK: - Import summary

    /// « du 3 septembre 2026 au 26 octobre 2026 »: the period spoken without month abbreviations.
    static func spokenPeriod(from first: String, to last: String) -> String {
        first == last ? first : String(localized: "du \(first) au \(last)", bundle: .module)
    }

    // MARK: - Internal

    private struct Value: Equatable {
        var text: String
    }

    /// A cardio set also speaks its distance: « 20 minutes, 3,2 kilomètres ».
    private static func value(reps: Int?, durationSeconds: Int?, distanceMeters: Double? = nil) -> Value? {
        if let reps, reps > 0 { return Value(text: PulseSpoken.repetitions(reps)) }
        if let durationSeconds, durationSeconds > 0 {
            let duration = PulseSpoken.duration(seconds: durationSeconds)
            guard let distanceMeters else { return Value(text: duration) }
            return Value(text: String(localized: "\(duration), \(PulseSpoken.kilometres(distanceMeters / 1_000))", bundle: .module))
        }
        return nil
    }

    /// The spoken load: « 70 kilos », « lest de 10 kilos », « assistance de 15 kilos »; `nil` when there is no load.
    private static func load(_ weightKg: Double, loadKind: LoadKind) -> String? {
        guard weightKg > 0 else { return nil }
        switch loadKind {
        case .external: return PulseSpoken.kilos(weightKg)
        case .bodyweight: return String(localized: "lest de \(PulseSpoken.kilos(weightKg))", bundle: .module)
        case .assisted: return String(localized: "assistance de \(PulseSpoken.kilos(weightKg))", bundle: .module)
        }
    }

    /// Values that repeat in a row are counted: [5, 5, 4] gives « 2 séries de 5 répétitions », « 4 répétitions ».
    private static func runs(of values: [Value]) -> [String] {
        var runs: [(value: Value, count: Int)] = []
        for value in values {
            if let last = runs.last, last.value == value {
                runs[runs.count - 1].count += 1
            } else {
                runs.append((value, 1))
            }
        }
        return runs.map { run in
            run.count == 1 ? run.value.text : String(localized: "\(sets(run.count)) de \(run.value.text)", bundle: .module)
        }
    }

}
