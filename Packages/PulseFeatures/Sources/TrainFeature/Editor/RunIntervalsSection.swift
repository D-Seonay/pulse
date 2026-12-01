import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Les blocs d'un fractionné dans l'éditeur de course : guidé ou non, puis l'échauffement, le nombre de répétitions, l'effort
/// (une durée ou une distance), la récupération et le retour au calme. Chaque pas à pas dit sa valeur en mots à VoiceOver.
struct RunIntervalsSection: View {
    static let minutesStep = 5
    static let effortSecondsStep = 15
    static let effortMetersStep = 50
    static let recoveryStep = 15

    let model: RunDayEditorModel

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.intervals != nil }, set: { model.setGuided($0) })) {
                Text(String(localized: "Fractionné guidé", bundle: .module))
                    .foregroundStyle(PulsePalette.text)
            }
            .tint(PulsePalette.run)
            .frame(minHeight: 44)
            .accessibilityIdentifier(TrainIdentifiers.runDayGuided)
            if let intervals = model.intervals {
                steppers(intervals)
            }
        } header: {
            Text(String(localized: "Fractionné", bundle: .module))
        } footer: {
            if let intervals = model.intervals {
                Text(PulseIntervalText.summary(intervals))
                    .accessibilityLabel(PulseIntervalText.summarySpoken(intervals))
            } else {
                Text(String(localized: "Guidé, la course annonce chaque bloc à voix haute et donne l'allure de chaque effort.",
                            bundle: .module))
            }
        }
    }

    @ViewBuilder
    private func steppers(_ intervals: IntervalWorkout) -> some View {
        stepper(String(localized: "Échauffement", bundle: .module), value: intervals.warmupMinutes,
                range: IntervalWorkout.warmupMinutesRange, step: Self.minutesStep,
                text: minutesText(intervals.warmupMinutes), spoken: minutesSpoken(intervals.warmupMinutes)) { value in
            model.updateIntervals { $0.warmupMinutes = value }
        }
        stepper(String(localized: "Répétitions", bundle: .module), value: intervals.repetitions,
                range: IntervalWorkout.repetitionRange, step: 1, text: "\(intervals.repetitions)",
                spoken: PulseSpoken.repetitions(intervals.repetitions)) { value in
            model.updateIntervals { $0.repetitions = value }
        }
        Picker(selection: Binding(get: { model.effortKind }, set: { model.setEffortKind($0) })) {
            Text(String(localized: "Durée", bundle: .module)).tag(RunGoalKind.duration)
            Text(String(localized: "Distance", bundle: .module)).tag(RunGoalKind.distance)
        } label: {
            Text(String(localized: "Effort", bundle: .module))
                .foregroundStyle(PulsePalette.text)
        }
        .frame(minHeight: 44)
        effortStepper(intervals.effort)
        stepper(String(localized: "Récupération", bundle: .module), value: intervals.recoverySeconds,
                range: IntervalWorkout.recoverySecondsRange, step: Self.recoveryStep,
                text: secondsText(intervals.recoverySeconds), spoken: secondsSpoken(intervals.recoverySeconds)) { value in
            model.updateIntervals { $0.recoverySeconds = value }
        }
        stepper(String(localized: "Retour au calme", bundle: .module), value: intervals.cooldownMinutes,
                range: IntervalWorkout.warmupMinutesRange, step: Self.minutesStep,
                text: minutesText(intervals.cooldownMinutes), spoken: minutesSpoken(intervals.cooldownMinutes)) { value in
            model.updateIntervals { $0.cooldownMinutes = value }
        }
    }

    @ViewBuilder
    private func effortStepper(_ effort: IntervalLength) -> some View {
        let name = String(localized: "Longueur de l'effort", bundle: .module)
        switch effort {
        case .seconds(let seconds):
            stepper(name, value: seconds, range: IntervalWorkout.effortSecondsRange, step: Self.effortSecondsStep,
                    text: PulseIntervalText.length(effort), spoken: PulseIntervalText.lengthSpoken(effort)) { value in
                model.updateIntervals { $0.effort = .seconds(value) }
            }
        case .meters(let meters):
            stepper(name, value: meters, range: IntervalWorkout.effortMetersRange, step: Self.effortMetersStep,
                    text: PulseIntervalText.length(effort), spoken: PulseIntervalText.lengthSpoken(effort)) { value in
                model.updateIntervals { $0.effort = .meters(value) }
            }
        }
    }

    // swiftlint:disable:next function_parameter_count
    private func stepper(_ name: String, value: Int, range: ClosedRange<Int>, step: Int, text: String, spoken: String,
                         set: @escaping (Int) -> Void) -> some View {
        Stepper(value: Binding(get: { value }, set: set), in: range, step: step) {
            Text(String(localized: "\(name) : \(text)", bundle: .module))
                .foregroundStyle(PulsePalette.text)
        }
        .accessibilityLabel(name)
        .accessibilityValue(spoken)
        .frame(minHeight: 44)
    }

    /// « 10 min », « aucun ».
    private func minutesText(_ minutes: Int) -> String {
        minutes == 0 ? String(localized: "aucun", bundle: .module) : PulseFormat.duration(minutes: minutes)
    }

    private func minutesSpoken(_ minutes: Int) -> String {
        minutes == 0 ? String(localized: "aucun", bundle: .module) : PulseSpoken.duration(seconds: minutes * 60)
    }

    /// « 1 min 30 », « aucune ».
    private func secondsText(_ seconds: Int) -> String {
        seconds == 0 ? String(localized: "aucune", bundle: .module) : PulseFormat.restDuration(seconds: seconds)
    }

    private func secondsSpoken(_ seconds: Int) -> String {
        seconds == 0 ? String(localized: "aucune", bundle: .module) : PulseSpoken.duration(seconds: seconds)
    }
}
