import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The « Progression » tab: estimated 1RM and best set, the plateau if there is one, a 90-day curve and projected trend,
/// the last sessions right under it, the long-term goal, then « Réglages de l'exercice » (increment, RPE, progression).
/// `onOpen` opens the detail screen of another exercise (the plateau variant).
struct ProgressionPane: View {
    let model: ExerciseSheetModel
    let onOpen: (ExerciseReference) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            indicators
            if let plateau = model.plateau {
                ObsidianCard {
                    ExercisePlateauView(title: String(localized: "Plateau possible", bundle: .module), plateau: plateau,
                                        variantName: model.plateauVariant?.name, calendar: model.calendar,
                                        onVariant: openVariant)
                }
            }
            chartCard
            sessions
            if model.trendState != .unavailable {
                LongTermGoalCard(model: model)
            }
            VStack(alignment: .leading, spacing: 10) {
                PulseSectionHeader(String(localized: "Réglages de l'exercice", bundle: .module))
                // A cardio machine has no load and no suggested progression: only the RPE is left to set.
                if model.info?.pattern.isCardio != true {
                    IncrementCard(model: model)
                }
                ExerciseOptionsCard(model: model)
            }
        }
    }

    // MARK: - Indicators

    private var indicators: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: PulseSpacing.md))
            : AnyLayout(HStackLayout(alignment: .top, spacing: PulseSpacing.md))
        return layout {
            Indicator(title: String(localized: "1RM estimé", bundle: .module), value: oneRepMaxText,
                      detail: changeText, detailColor: changeColor,
                      spoken: TrainText.indicatorSpoken(title: ExerciseSheetModel.oneRepMaxName, value: model.oneRepMaxSpokenText,
                                                        detail: model.oneRepMaxChangeSpokenText))
            Indicator(title: String(localized: "Meilleure série", bundle: .module), value: bestSetText,
                      detail: model.bestSet.map { model.dateText($0.date) }, detailColor: PulsePalette.text2,
                      spoken: TrainText.indicatorSpoken(title: String(localized: "Meilleure série", bundle: .module),
                                                        value: model.bestSetSpokenText,
                                                        detail: model.bestSet.map { model.dateText($0.date) }))
        }
    }

    /// Opens the detail screen of the plateau variant; `nil` without a variant.
    private var openVariant: (() -> Void)? {
        guard let reference = model.plateauVariant?.reference else { return nil }
        return { onOpen(reference) }
    }

    private var oneRepMaxText: String {
        model.currentOneRepMax.map { PulseUnits.current.weight($0, maxFractionDigits: 1) } ?? "—"
    }

    /// « +2,5 kg en 30 jours »; nothing without a session from 30 days ago or more.
    private var changeText: String? {
        guard let change = model.oneRepMaxChange30Days else { return nil }
        let sign = change > 0 ? "+" : (change < 0 ? "\u{2212}" : "")
        return String(localized: "\(sign)\(PulseUnits.current.weight(abs(change), maxFractionDigits: 1)) en 30 jours", bundle: .module)
    }

    private var changeColor: Color {
        guard let change = model.oneRepMaxChange30Days else { return PulsePalette.text2 }
        // A drop is not an alert: the « − » sign says it, the signal stays for what calls for action (issue #331).
        return change > 0 ? PulsePalette.ok : PulsePalette.text2
    }

    /// « 72,5 × 5 », « −15 × 8 » assisted; « 12 répétitions » without a load; « — » without a set.
    private var bestSetText: String {
        model.bestSet?.text ?? "—"
    }

    // MARK: - Curve

    private var chartCard: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(localized: "1RM estimé, 90 jours", bundle: .module))
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text(String(localized: "formule de Brzycki", bundle: .module))
                        .font(.caption)
                        .foregroundStyle(PulsePalette.muted)
                }
                if let summary = model.chartSummary, let descriptor = model.chartDescriptor {
                    ExerciseProgressionChart(points: model.chart, projection: model.projection, summary: summary,
                                             descriptor: descriptor, spokenPoint: { model.pointSpoken($0) })
                } else {
                    Text(String(localized: "Aucune séance de charge sur 90 jours : la courbe apparaîtra avec la prochaine.",
                                bundle: .module))
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
                trend
            }
        }
    }

    /// « Rythme actuel : +1,8 kg de 1RM estimé par mois », and the prompt to enter training age when the projection starts
    /// from the first session.
    @ViewBuilder
    private var trend: some View {
        if let text = model.trendText {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(model.trendState == .notEnoughData ? PulsePalette.text2 : PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(model.trendSpokenText ?? text)
        }
        if model.asksTrainingAge {
            Text(String(localized: "Renseigne ton ancienneté en musculation (Paramètres) pour une projection plus juste.",
                        bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Sessions

    @ViewBuilder
    private var sessions: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(String(localized: "Dernières séances", bundle: .module))
            if model.recentSessions.isEmpty {
                Text(String(localized: "Aucune séance enregistrée avec cet exercice.", bundle: .module))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
            } else {
                ObsidianCard {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(model.recentSessions) { line in
                            SessionLineRow(line: line, dateText: model.dateText(line.date))
                        }
                    }
                }
            }
        }
    }
}

/// A key figure card: label, value, detail.
private struct Indicator: View {
    let title: String
    let value: String
    let detail: String?
    let detailColor: Color
    /// The card spoken in words: « Maximum estimé sur une répétition, 80 kilos, en hausse de 2,5 kilos en 30 jours ».
    let spoken: String

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.xs) {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                Text(value)
                    .font(PulseFont.value(.title2))
                    .foregroundStyle(PulsePalette.text)
                    // Shrinks rather than wraps: « 12 répétitions » went on two lines next to a one-line « 1RM estimé ».
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let detail {
                    Text(detail)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(detailColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        }
    }
}

/// « 26 octobre · 72,5 × 5 · RPE 8 », the session's estimated 1RM on the right (the tonnage without an external load) and la
/// mention « record » en or.
private struct SessionLineRow: View {
    let line: ExerciseHistoryLine
    let dateText: String

    var body: some View {
        HStack(alignment: .top, spacing: PulseSpacing.md) {
            Image(systemName: line.hasRecord ? "trophy.fill" : "dumbbell.fill")
                .foregroundStyle(line.hasRecord ? PulsePalette.gold : PulsePalette.text2)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                HStack(spacing: 6) {
                    Text(dateText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                    // Beside the date, not under the 1RM: the session's record can be another kind (a heavier 5 reps).
                    if line.hasRecord {
                        Text(String(localized: "record", bundle: .module))
                            .font(.caption)
                            .foregroundStyle(PulsePalette.gold)
                    }
                }
                Text(details)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(valueText)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TrainText.spokenHistoryLine(line, dateText: dateText))
    }

    /// « 1RM 81,6 kg », what the record and the curve measure; « 1 800 kg » of tonnage without an estimate.
    private var valueText: String {
        let units = PulseUnits.current
        guard let oneRepMax = line.oneRepMaxKg else {
            return "\(units.weightNumber(line.tonnageKg, maxFractionDigits: 0, grouped: true)) \(units.weightSymbol)"
        }
        return String(localized: "1RM \(units.weight(oneRepMax, maxFractionDigits: 1))", bundle: .module)
    }

    /// « 70 × 5 · 5 · RPE 8,5 ».
    private var details: String {
        guard let rpe = line.maxRPE else { return line.setsText }
        return String(localized: "\(line.setsText) · RPE \(PulseFormat.decimal(rpe, maxFractionDigits: 1))", bundle: .module)
    }
}

/// The setting for the exercise's load increment: from 0.25 to 20 kg in steps of 0.25 kg, or from 0.5 to 44 lb in steps of 0.25 lb.
private struct IncrementCard: View {
    let model: ExerciseSheetModel

    var body: some View {
        ObsidianCard {
            Stepper(value: incrementBinding, in: TrainUnits.incrementRange(units: units), step: TrainUnits.incrementStep) {
                VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                    Text(String(localized: "Incrément de charge", bundle: .module))
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                    Text(verbatim: TrainUnits.incrementText(model.increment, units: units))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
            .accessibilityLabel(String(localized: "Incrément de charge", bundle: .module))
            .accessibilityValue(TrainUnits.incrementSpoken(model.increment, units: units))
            .frame(minHeight: PulseMetrics.minTapTarget)
        }
    }

    private var units: PulseUnits { .current }

    /// The increment in the displayed unit; an unchanged displayed value writes nothing.
    private var incrementBinding: Binding<Double> {
        let units = units
        return Binding(get: { TrainUnits.displayedIncrement(model.increment, units: units) }, set: { value in
            guard value != TrainUnits.displayedIncrement(model.increment, units: units) else { return }
            Task { await model.setIncrement(units.kilograms(displayed: value)) }
        })
    }
}
