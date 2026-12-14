import Foundation
import PulseDomain
import PulseRecoveryEngine

/// Le remplacement d'un exercice en séance (spec M4 §8.3, §19.3) : les alternatives à proposer, puis l'exercice remplaçant
/// prêt à saisir. Pur : l'historique, les réglages et le profil sont lus avant l'appel.
public enum ReplacementPlanner {
    public static let alternativeCount = 3

    /// Jusqu'à trois alternatives : celles que le contenu donne pour l'exercice, puis d'autres exercices du même plan de
    /// mouvement, toutes faisables avec le matériel du profil et sans zone à risque qu'il déclare douloureuse, ni zone d'une
    /// douleur en cours (`avoiding`, #245). Les exercices de `excluding` (ceux déjà faits ou remplacés dans la séance) sont écartés.
    public static func alternatives(for reference: ExerciseReference, directory: ExerciseDirectory, profile: UserProfile?,
                                    excluding: Set<ExerciseReference>, avoiding: Set<PainArea> = []) -> [ExerciseInfo] {
        guard let original = directory.info(reference) else { return [] }
        let allowed = (profile?.equipmentAccess ?? .fullGym).allowedEquipment
        let pains = Set(profile?.painAreas ?? []).union(avoiding)
        func isSuitable(_ info: ExerciseInfo) -> Bool {
            info.reference != reference && !excluding.contains(info.reference) && info.isActive
                && allowed.contains(info.equipment) && (info.content?.riskAreas ?? []).allSatisfy { !pains.contains($0) }
        }
        let listed = (original.content?.alternatives ?? []).compactMap { directory.info(.content(id: $0)) }
        let samePattern = directory.active.filter { $0.pattern == original.pattern }
            .sorted { ($0.isCompound == original.isCompound ? 0 : 1, $0.name) < ($1.isCompound == original.isCompound ? 0 : 1, $1.name) }
        var picked: [ExerciseInfo] = []
        for info in listed + samePattern where isSuitable(info) && !picked.contains(where: { $0.reference == info.reference }) {
            picked.append(info)
            if picked.count == alternativeCount { break }
        }
        return picked
    }

    // swiftlint:disable function_parameter_count
    /// Les séries restantes de `exercise` passées à `reference` : autant de séries de travail que celles qui n'étaient pas
    /// validées, la même fourchette (`targetRange`), le même repos et le même plafond de RPE. Une machine de cardio qui
    /// remplace un exercice chargé, ou l'inverse, prend sa cible par défaut (`RoutineRules.defaultTarget(for:)`). Avec un
    /// historique, les valeurs proposées viennent de lui (§8.1) ; sans, de la charge équivalente au 1RM estimé de l'exercice
    /// remplacé, affichée comme une proposition à ajuster. `nil` quand il ne reste aucune série à remplacer. `loadFactor`
    /// baisse les charges venues de l'historique comme au lancement (0,9 en décharge) ; la charge équivalente part de
    /// l'exercice remplacé, déjà baissé.
    public static func replacement(of exercise: LiveExercise, with reference: ExerciseReference, reason: ReplacementReason,
                                   directory: ExerciseDirectory, history: [WorkoutSet], settings: ExerciseSettings?,
                                   profile: UserProfile?, policy: ProgressionPolicy, loadFactor: Double = 1) -> LiveExercise? {
        let remaining = exercise.sets.filter { $0.setType != .warmup && $0.completedAt == nil }
        guard !remaining.isEmpty else { return nil }
        let info = directory.info(reference)
        let target = RoutineRules.defaultTarget(for: info)
        let sameKind = exercise.showsLoad == !(info?.pattern.isCardio ?? false)
        let range = sameKind ? targetRange(of: remaining, from: exercise, to: info?.tracksDuration ?? false) : target.range
        let routineExercise = RoutineExercise(order: 0, exercise: reference, sets: sameKind ? remaining.count : target.sets,
                                              repsMin: range.lowerBound,
                                              repsMax: range.upperBound, targetRPE: exercise.rpeCap ?? 8,
                                              restSeconds: exercise.restSeconds)
        var replacement = LiveSessionPlanner.exercise(
            reference, directory: directory, history: history, settings: settings, profile: profile, policy: policy,
            workedMuscles: Set(directory.info(exercise.exercise)?.primaryMuscles ?? []), routineExercise: routineExercise,
            loadFactor: loadFactor)
        replacement.restSeconds = exercise.restSeconds
        // Un remplaçant dont le RPE est coupé n'a pas de plafond de RPE (issue #153).
        replacement.rpeCap = replacement.asksRPE ? exercise.rpeCap : nil
        replacement.supersetGroup = exercise.supersetGroup
        replacement.replacedExercise = exercise.exercise
        replacement.replacementReason = reason
        if history.isEmpty, let load = equivalentLoad(from: exercise, to: replacement, targetReps: range.upperBound,
                                                       directory: directory, profile: profile, settings: settings) {
            replacement.sets = replacement.sets.map { set in
                guard set.setType != .warmup else { return set }
                var estimated = set
                estimated.proposed.weightKg = load
                estimated.weightKg = load
                return estimated
            }
            replacement.dayNote = String(localized: "Remplace \(exercise.name) · charge estimée, à ajuster", bundle: .module)
        } else {
            replacement.dayNote = String(localized: "Remplace \(exercise.name)", bundle: .module)
        }
        return replacement
    }
    // swiftlint:enable function_parameter_count

    /// La fourchette des séries restantes, en secondes pour un exercice tenu, en répétitions sinon. Un remplaçant qui ne se
    /// compte pas de la même façon (secondes contre répétitions), ou des séries sans valeur, reprennent la fourchette d'un
    /// exercice ajouté (`RoutineEditor.defaultRange`).
    static func targetRange(of remaining: [LiveSet], from exercise: LiveExercise, to tracksDuration: Bool) -> ClosedRange<Int> {
        let fallback = RoutineEditor.defaultRange(tracksDuration: tracksDuration)
        guard exercise.tracksDuration == tracksDuration else { return fallback }
        let values = remaining.compactMap { set in
            tracksDuration ? (set.proposed.durationSeconds ?? set.durationSeconds) : (set.proposed.reps ?? set.reps)
        }
        guard let low = values.min(), let high = values.max() else { return fallback }
        return low...high
    }

    /// La charge équivalente (§8.3) : le 1RM estimé sur ce que l'exercice remplacé allait faire (première série restante),
    /// à défaut sur sa meilleure série validée, passé d'un matériel à l'autre, et arrondi sur la barre de l'exercice remplaçant
    /// (retenue dans `settings`, sinon devinée). Rien pour un exercice tenu : une durée ne s'échange pas contre une charge.
    static func equivalentLoad(from original: LiveExercise, to replacement: LiveExercise, targetReps: Int,
                               directory: ExerciseDirectory, profile: UserProfile?, settings: ExerciseSettings? = nil) -> Double? {
        guard original.loadKind == .external, replacement.loadKind == .external,
              !original.tracksDuration, !replacement.tracksDuration,
              let from = directory.info(original.exercise)?.equipment,
              let toInfo = directory.info(replacement.exercise) else { return nil }
        let working = original.sets.filter { $0.setType != .warmup }
        let next = working.first { $0.completedAt == nil }
        let candidates = ([next].compactMap { $0 } + working.filter { $0.completedAt != nil })
        let oneRepMax = candidates.compactMap { set -> Double? in
            guard let weight = set.weightKg ?? set.proposed.weightKg, let reps = set.reps ?? set.proposed.reps else { return nil }
            return OneRepMax.brzycki(weightKg: weight, reps: reps)
        }.max()
        guard let oneRepMax else { return nil }
        return EquivalentLoad.estimate(oneRepMaxKg: oneRepMax, switching: (from, toInfo.equipment), targetReps: targetReps,
                                       rounding: LiveSessionPlanner.rounding(for: toInfo, profile: profile, settings: settings),
                                       incrementKg: replacement.incrementKg)
    }
}
