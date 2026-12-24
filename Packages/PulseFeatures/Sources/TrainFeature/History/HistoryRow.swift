import PulseDesignSystem
import PulseDomain
import SwiftUI

/// A session in the history: title and marks (« Hevy », « Abandonnée »), date and duration, sets, tonnage and records, then the goals
/// reached when the session had any.
struct HistoryRow: View {
    let line: HistoryLine
    let dateText: String
    /// The date written out in full, for VoiceOver.
    let spokenDateText: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            titleLine
            Text(dateAndDuration)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
            Text(TrainText.historyVolume(line))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
            if let goals = TrainText.goals(line.goals) {
                Label(goals, systemImage: "target")
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TrainText.historyRowSpoken(line, spokenDate: spokenDateText))
    }

    /// The title, marks and records: on one line, or in a column at accessibility sizes where the title would be squeezed.
    private var titleLine: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            Text(line.title)
                .font(.body.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            if line.isImported {
                Badge(text: String(localized: "Hevy", bundle: .module), color: PulsePalette.text2)
            }
            if line.isAbandoned {
                Badge(text: String(localized: "Abandonnée", bundle: .module), color: PulsePalette.text2)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            if line.recordCount > 0 {
                Label(String(line.recordCount), systemImage: "trophy.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.gold)
                    .labelStyle(.titleAndIcon)
            }
        }
    }

    private var dateAndDuration: String {
        guard let minutes = line.durationMinutes, minutes > 0 else { return dateText }
        return "\(dateText) · \(PulseFormat.duration(minutes: minutes))"
    }

    static func tonnage(_ kilograms: Double) -> String {
        PulseUnits.current.weight(kilograms, maxFractionDigits: 0, grouped: true)
    }
}

/// A text pill (« Hevy », « Abandonnée »).
struct Badge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
    }
}
