import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The recap of a mixed session in the detail screen, in place of the set list: the total, the run and station times, then one
/// row per step with its split and its difference from the previous session of the day.
struct SessionMixedSection: View {
    let model: SessionDetailModel

    var body: some View {
        if let recap = model.mixedRecap {
            totals(recap)
            steps
        }
    }

    private func totals(_ recap: MixedRecap) -> some View {
        Section {
            HStack(alignment: .top, spacing: PulseSpacing.md) {
                tile(MixedDetailText.clock(seconds: recap.totalSeconds), String(localized: "Temps total", bundle: .module),
                     seconds: recap.totalSeconds, delta: recap.totalDeltaSeconds)
                tile(MixedDetailText.clock(seconds: recap.runSeconds), String(localized: "Course", bundle: .module),
                     seconds: recap.runSeconds, delta: nil)
                tile(MixedDetailText.clock(seconds: recap.stationSeconds), String(localized: "Stations", bundle: .module),
                     seconds: recap.stationSeconds, delta: nil)
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(PulsePalette.surface)
    }

    private func tile(_ value: String, _ name: String, seconds: Double, delta: Double?) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(PulseFont.value(.title3).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let text = MixedDetailText.delta(delta) {
                MixedDetailDelta(text: text, seconds: delta)
            }
            Text(name)
                .pulseEyebrow()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue([MixedDetailText.spokenClock(seconds: seconds), MixedDetailText.deltaSpoken(delta)]
            .compactMap { $0 }.joined(separator: ", "))
    }

    private var steps: some View {
        Section {
            ForEach(model.mixedLines) { line in
                if model.mixedShowsRounds, line.isFirstOfRound {
                    Text(String(localized: "Tour \(line.round)", bundle: .module))
                        .pulseEyebrow()
                        .accessibilityAddTraits(.isHeader)
                }
                MixedDetailRow(line: line)
            }
        } header: {
            Text(String(localized: "Étapes", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}

private struct MixedDetailRow: View {
    let line: MixedRecapLine

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PulseSpacing.md) {
            VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                Text(line.name)
                    .font(.body.weight(.semibold))
                Text(line.target)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(PulsePalette.text2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(line.time)
                .font(PulseFont.value(.body, weight: .semibold).monospacedDigit())
            if let text = line.deltaText {
                MixedDetailDelta(text: text, seconds: line.deltaSeconds)
                    .frame(minWidth: 56, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(line.name), \(line.target)")
        .accessibilityValue([line.spokenTime, line.deltaSpoken].compactMap { $0 }.joined(separator: ", "))
    }
}

/// « −0:12 » in gold when faster, « +0:08 » in grey when slower: the sign says it, the colour only repeats it.
private struct MixedDetailDelta: View {
    let text: String
    let seconds: Double?

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(color)
    }

    private var color: Color {
        guard let rounded = seconds.map({ Int($0.rounded()) }), rounded != 0 else { return PulsePalette.muted }
        return rounded < 0 ? PulsePalette.gold : PulsePalette.text2
    }
}
