import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The recap of the saved mixed session: the total (or the time of the completed steps when stopped), the run and station
/// times, one row per completed step with its split and its signed difference from the last session of the day, the overall
/// RPE and the note. « Terminer » writes them and closes.
struct MixedRecapView: View {
    @Bindable var model: MixedRecapModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseSpacing.lg) {
                header
                MixedRecapTotals(model: model)
                MixedRecapSteps(model: model)
                ObsidianCard { MixedEffortPicker(selection: $model.rpe) }
                noteField
            }
            .padding(PulseMetrics.spacing)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(String(localized: "Récap", bundle: .module))
        .pulseInlineTitle()
        .pulseScreenBackground(aura: 0.5)
        .mixedActionBar(opaque: true) {
            Button {
                Task { await model.finish() }
            } label: {
                Text(String(localized: "Terminer", bundle: .module))
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(model.isSaving)
            .accessibilityIdentifier(MixedIdentifiers.recapFinish)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xs) {
            Text(model.isStopped ? String(localized: "Séance arrêtée", bundle: .module)
                 : String(localized: "Séance terminée", bundle: .module))
                .font(PulseFont.title(.title2))
                .accessibilityAddTraits(.isHeader)
            Text("\(model.title) · \(model.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(PulseLocale.current)))")
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
        }
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "Note", bundle: .module))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
            TextField(String(localized: "Comment s'est passée la séance ?", bundle: .module), text: $model.note, axis: .vertical)
                .lineLimit(2...6)
                .padding(12)
                .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous))
        }
    }
}

/// The total, with its difference when both sessions did the same steps, then the run and station times.
private struct MixedRecapTotals: View {
    let model: MixedRecapModel

    var body: some View {
        VStack(spacing: PulseSpacing.sm) {
            tile(model.totalText, model.totalTitle, seconds: model.recap.totalSeconds, delta: model.recap.totalDeltaSeconds)
            HStack(spacing: PulseSpacing.sm) {
                tile(MixedScreenText.roundedClock(seconds: model.recap.runSeconds), String(localized: "Course", bundle: .module),
                     seconds: model.recap.runSeconds, delta: nil)
                tile(MixedScreenText.roundedClock(seconds: model.recap.stationSeconds),
                     String(localized: "Stations", bundle: .module), seconds: model.recap.stationSeconds, delta: nil)
            }
        }
    }

    private func tile(_ value: String, _ name: String, seconds: Double, delta: Double?) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(PulseFont.value(.title).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let deltaText = MixedScreenText.delta(delta) {
                MixedDeltaText(text: deltaText, seconds: delta)
            }
            Text(name)
                .pulseEyebrow()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(PulsePalette.surface, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusSmall, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue([MixedScreenText.roundedSpokenClock(seconds: seconds), MixedScreenText.deltaSpoken(delta)]
            .compactMap { $0 }.joined(separator: ", "))
    }
}

/// One row per completed step, grouped by round when there are several.
private struct MixedRecapSteps: View {
    let model: MixedRecapModel

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                PulseSectionHeader(String(localized: "Étapes", bundle: .module))
                ForEach(model.rows) { row in
                    if model.rounds > 1, row.position.index == 0 {
                        Text(String(localized: "Tour \(row.position.round)", bundle: .module))
                            .pulseEyebrow()
                            .padding(.top, PulseSpacing.xs)
                            .accessibilityAddTraits(.isHeader)
                    }
                    MixedRecapRowView(row: row)
                }
            }
        }
    }
}

private struct MixedRecapRowView: View {
    let row: MixedRecapModel.Row

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.md) {
            VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                Text(row.name)
                    .font(.body.weight(.semibold))
                Text(row.target)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(PulsePalette.text2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.time)
                .font(PulseFont.value(.body, weight: .semibold).monospacedDigit())
            if let deltaText = row.deltaText {
                MixedDeltaText(text: deltaText, seconds: row.deltaSeconds)
                    .frame(minWidth: 56, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.name), \(row.target)")
        .accessibilityValue([row.spokenTime, row.deltaSpoken].compactMap { $0 }.joined(separator: ", "))
    }
}

/// « −0:12 » in gold when faster, « +0:08 » in grey when slower: the sign says it, the colour only repeats it.
private struct MixedDeltaText: View {
    let text: String
    let seconds: Double?

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Self.color(seconds))
    }

    static func color(_ seconds: Double?) -> Color {
        guard let rounded = seconds.map({ Int($0.rounded()) }), rounded != 0 else { return PulsePalette.muted }
        return rounded < 0 ? PulsePalette.gold : PulsePalette.text2
    }
}
