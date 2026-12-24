import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// An exercise of the routine: a header that sums up its settings and, expanded, the controls for each (spec M4 §11.2): sets,
/// rep range (or seconds) common or per set, RPE, rest, superset, removal.
struct RoutineExerciseEditor: View {
    let model: RoutineEditorModel
    let index: Int
    let isExpanded: Bool
    let onToggle: () -> Void
    @State private var confirmsRemoval = false

    var body: some View {
        if model.day.exercises.indices.contains(index) {
            let exercise = model.day.exercises[index]
            VStack(alignment: .leading, spacing: 12) {
                header(exercise)
                if isExpanded {
                    controls(exercise)
                }
            }
            .padding(.vertical, 4)
            .confirmationDialog(String(localized: "Retirer \(model.name(of: exercise.exercise)) de la routine ?", bundle: .module),
                                isPresented: $confirmsRemoval, titleVisibility: .visible) {
                Button(String(localized: "Retirer", bundle: .module), role: .destructive) {
                    onToggle()
                    model.remove(at: index)
                }
                Button(String(localized: "Annuler", bundle: .module), role: .cancel) {}
            }
        }
    }

    // MARK: - Header

    private func header(_ exercise: RoutineExercise) -> some View {
        let name = model.name(of: exercise.exercise)
        let tracksDuration = model.tracksDuration(exercise.exercise)
        let summary = TrainText.routineExerciseSummary(exercise, tracksDuration: tracksDuration)
        let hasIssue = model.issues[index] != nil
        let supersetLabel = model.supersetLabel(at: index)
        return Button(action: onToggle) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                    // An error does not rely on color alone: an icon precedes the summary while the row is collapsed.
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        if hasIssue {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .accessibilityHidden(true)
                        }
                        Text(summary)
                    }
                    .font(.footnote)
                    .foregroundStyle(hasIssue ? PulsePalette.bad : PulsePalette.text2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let supersetLabel {
                    Badge(text: supersetLabel, color: PulsePalette.text2)
                }
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        // An explicit style: only the header responds to the tap, not the controls of the row.
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TrainText.routineExerciseLabel(name: name, exercise: exercise, tracksDuration: tracksDuration,
                                                           hasIssue: hasIssue, supersetLabel: supersetLabel))
        .accessibilityHint(isExpanded ? String(localized: "Replie les réglages", bundle: .module)
                            : String(localized: "Déplie les réglages", bundle: .module))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Controls

    @ViewBuilder
    private func controls(_ exercise: RoutineExercise) -> some View {
        Stepper(value: Binding(get: { exercise.sets }, set: { model.setSets($0, at: index) }), in: RoutineRules.sets) {
            label(String(localized: "Séries : \(exercise.sets)", bundle: .module))
        }
        .accessibilityLabel(String(localized: "Séries", bundle: .module))
        .accessibilityValue(TrainText.sets(exercise.sets))
        .frame(minHeight: 44)
        Toggle(isOn: Binding(get: { exercise.setTargets != nil }, set: { model.setPerSetTargets($0, at: index) })) {
            label(String(localized: "Par série", bundle: .module))
        }
        .frame(minHeight: 44)
        repetitions(exercise)
        pacing(exercise)
        options(exercise)
    }

    /// The target RPE and the rest.
    @ViewBuilder
    private func pacing(_ exercise: RoutineExercise) -> some View {
        Stepper(value: Binding(get: { exercise.targetRPE }, set: { model.setRPE($0, at: index) }), in: RoutineRules.rpe,
                step: RoutineRules.rpeStep) {
            label(String(localized: "RPE cible : \(PulseFormat.decimal(exercise.targetRPE, maxFractionDigits: 1))", bundle: .module))
        }
        .accessibilityLabel(String(localized: "RPE cible", bundle: .module))
        .accessibilityValue(PulseFormat.decimal(exercise.targetRPE, maxFractionDigits: 1))
        .frame(minHeight: 44)
        Stepper(value: Binding(get: { exercise.restSeconds }, set: { model.setRest($0, at: index) }), in: RoutineRules.rest,
                step: RoutineRules.restStep) {
            label(String(localized: "Repos : \(PulseFormat.restDuration(seconds: exercise.restSeconds))", bundle: .module))
        }
        .accessibilityLabel(String(localized: "Repos", bundle: .module))
        .accessibilityValue(PulseSpoken.duration(seconds: exercise.restSeconds))
        .frame(minHeight: 44)
    }

    /// The superset, the errors and the removal.
    @ViewBuilder
    private func options(_ exercise: RoutineExercise) -> some View {
        Toggle(isOn: Binding(get: { model.isSuperset(at: index) }, set: { _ in model.toggleSuperset(at: index) })) {
            label(String(localized: "Super set avec l'exercice suivant", bundle: .module))
        }
        .disabled(!model.canToggleSuperset(at: index))
        .frame(minHeight: 44)
        // The increment is a setting of the exercise, written right away: it is set on its detail screen, not in the draft of the
        // routine that « Annuler » discards.
        ForEach(model.issues[index] ?? [], id: \.self) { issue in
            Text(issue.message(tracksDuration: model.tracksDuration(exercise.exercise)))
                .font(.footnote)
                .foregroundStyle(PulsePalette.bad)
        }
        // Without a borderless style, a button in a list row takes the whole row: a tap on a stepper would trigger it.
        Button(role: .destructive) {
            confirmsRemoval = true
        } label: {
            Label(String(localized: "Retirer de la routine", bundle: .module), systemImage: "trash")
        }
        .buttonStyle(.borderless)
        .frame(minHeight: 44)
    }

    /// The common range, or a range per set.
    @ViewBuilder
    private func repetitions(_ exercise: RoutineExercise) -> some View {
        let held = model.tracksDuration(exercise.exercise)
        let step = model.isCardio(exercise.exercise) ? 60 : (held ? 5 : 1)
        if let targets = exercise.setTargets {
            ForEach(Array(targets.enumerated()), id: \.offset) { position, target in
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(localized: "Série \(position + 1)", bundle: .module))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(PulsePalette.text2)
                    RangeSteppers(target: target, held: held, step: step, setNumber: position + 1) {
                        model.updateSetTarget($0, set: position, at: index)
                    }
                }
            }
        } else {
            RangeSteppers(target: SetTarget(repsMin: exercise.repsMin, repsMax: exercise.repsMax), held: held, step: step) {
                model.setRange($0, at: index)
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(PulsePalette.text)
    }
}

/// Two steppers, minimum and maximum of a range: raising the minimum above the maximum pushes the maximum, and the reverse.
private struct RangeSteppers: View {
    let target: SetTarget
    let held: Bool
    /// The step: one rep, 5 s for a held exercise, one minute for a cardio machine.
    let step: Int
    /// The number of the set (starting at 1) when the range belongs to one set; `nil` for the common range.
    var setNumber: Int?
    let onChange: (SetTarget) -> Void

    var body: some View {
        let bounds = held ? RoutineRules.seconds : RoutineRules.reps
        Stepper(value: Binding(get: { target.repsMin }, set: { onChange(SetTarget(repsMin: $0, repsMax: max($0, target.repsMax))) }),
                in: bounds, step: step) {
            let low = shown(target.repsMin)
            Text(String(localized: "Minimum : \(low.value) \(low.unit)", bundle: .module))
                .foregroundStyle(PulsePalette.text)
        }
        .accessibilityLabel(TrainText.rangeStepperLabel(isMaximum: false, tracksDuration: held, setNumber: setNumber))
        .accessibilityValue(TrainText.rangeStepperValue(target.repsMin, tracksDuration: held))
        .frame(minHeight: 44)
        Stepper(value: Binding(get: { target.repsMax }, set: { onChange(SetTarget(repsMin: min(target.repsMin, $0), repsMax: $0)) }),
                in: bounds, step: step) {
            let high = shown(target.repsMax)
            Text(String(localized: "Maximum : \(high.value) \(high.unit)", bundle: .module))
                .foregroundStyle(PulsePalette.text)
        }
        .accessibilityLabel(TrainText.rangeStepperLabel(isMaximum: true, tracksDuration: held, setNumber: setNumber))
        .accessibilityValue(TrainText.rangeStepperValue(target.repsMax, tracksDuration: held))
        .frame(minHeight: 44)
    }

    /// The displayed value and its unit: « 8 rép. », « 30 s », « 20 min » for a cardio machine set by the minute.
    private func shown(_ value: Int) -> (value: Int, unit: String) {
        guard held else { return (value, String(localized: "rép.", bundle: .module)) }
        if step == 60, SetDurationText.isInMinutes(value) { return (value / 60, "min") }
        return (value, String(localized: "s", bundle: .module))
    }
}

extension RoutineIssue {
    /// What to fix, in one sentence.
    func message(tracksDuration: Bool) -> String {
        switch self {
        case .sets:
            String(localized: "Entre 1 et 10 séries.", bundle: .module)
        case .reps where tracksDuration:
            String(localized: "Entre 5 secondes et 90 minutes, le minimum sous le maximum.", bundle: .module)
        case .reps:
            String(localized: "Entre 1 et 30 répétitions, le minimum sous le maximum.", bundle: .module)
        case .rpe:
            String(localized: "RPE entre 6 et 10, par pas de 0,5.", bundle: .module)
        case .rest:
            String(localized: "Repos entre 0 et 5 min, par pas de 15 s.", bundle: .module)
        case .setTargets:
            String(localized: "Une fourchette par série, le minimum sous le maximum.", bundle: .module)
        }
    }
}
