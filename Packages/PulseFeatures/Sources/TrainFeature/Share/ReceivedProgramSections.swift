import PulseDesignSystem
import SwiftUI

/// The program of a link, as its sheet shows it: its name, its week from Monday to Sunday, each routine with its exercises
/// and each run with its goal, then what the reader has to say about it.
struct ReceivedProgramSections: View {
    let summary: ReceivedProgramSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(summary.name)
                .font(PulseFont.title(.title, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let sessions = summary.sessionsLine {
                Text(sessions)
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            PulseSectionHeader(String(localized: "Semaine", bundle: .module))
            PulseListCard {
                ForEach(summary.week.indices, id: \.self) { index in
                    ReceivedWeekRow(row: summary.week[index])
                }
            }
        }
        ForEach(summary.days) { day in
            VStack(alignment: .leading, spacing: 8) {
                PulseSectionHeader(day.name)
                PulseListCard {
                    ForEach(day.rows.indices, id: \.self) { index in
                        ReceivedDayRow(row: day.rows[index], isRun: day.isRun)
                    }
                }
            }
        }
        ForEach(summary.notices, id: \.self) { notice in
            Text(notice)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// « Lundi » and what the week places on it. The day's name goes under the weekday at accessibility sizes.
private struct ReceivedWeekRow: View {
    let row: ReceivedProgramSummary.Row
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            Text(row.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .frame(minWidth: dynamicTypeSize.isAccessibilitySize ? nil : 84, alignment: .leading)
            Text(row.detail)
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .pulseListRow()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }
}

/// An exercise and its sets (« Développé couché à la barre », « 4 × 6–10 »), or the one line of a run behind a runner.
private struct ReceivedDayRow: View {
    let row: ReceivedProgramSummary.Row
    let isRun: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            if isRun {
                Image(systemName: "figure.run")
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
            }
            Text(row.title)
                .foregroundStyle(PulsePalette.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !row.detail.isEmpty {
                Text(row.detail)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(PulsePalette.text2)
                    .layoutPriority(1)
            }
        }
        .pulseListRow()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }
}
