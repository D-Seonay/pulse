import Foundation
import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// The Records view (spec M7 §10): strength records, which open the exercise progression, recent records, then the best race
/// times. A record ignores the period; it only serves to mark what was beaten within it, and a sentence at the top of the
/// view says so.
struct RecordsSection: View {
    let records: RecordStats
    let window: StatsWindow
    /// Opens the exercise detail screen on the Progression tab.
    let open: (ExerciseReference) -> Void
    /// The record whose share sheet is open (long press › « Partager ce record »).
    @State private var sharing: ShareCardContent?

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            // Under the period chips, before the cards: the period does not choose the records displayed.
            StatsNote(text: Self.periodNote)
            StrengthRecordsCard(lines: records.strength, window: window, open: open) { sharing = $0 }
            RecentRecordsCard(days: records.recent, window: window, open: open)
            RunRecordsCard(runs: records.runs, window: window) { sharing = $0 }
        }
        .shareCardSheet(content: $sharing)
    }

    /// The sentence at the top of the view. Two marks, two notions: « nouveau » (Strength, Run) says a record beaten in the chosen
    /// period (in strength, the gain is shown in its place when a record from before the period exists), « premier » (Recent
    /// records, `StatsText.firstRecordMark`) a very first result on a criterion, whatever the period.
    static var periodNote: String {
        String(localized: """
            Records de tout l'historique : la période choisie ne sert qu'à marquer ceux battus pendant celle-ci, d'un gain ou \
            de « nouveau ». « premier » : aucun résultat d'avant sur ce critère.
            """, bundle: .module)
    }

    static var newMark: String { String(localized: "nouveau", bundle: .module) }

    static var shareTitle: String { String(localized: "Partager ce record", bundle: .module) }
}

public extension View {
    /// Long press › « Partager ce record », and the same action for VoiceOver. With no content (no record), nothing.
    func recordShareMenu(_ content: ShareCardContent?, share: @escaping (ShareCardContent) -> Void) -> some View {
        contextMenu {
            if let content {
                Button { share(content) } label: { Label(RecordsSection.shareTitle, systemImage: "square.and.arrow.up") }
            }
        }
        .accessibilityAction(named: RecordsSection.shareTitle) {
            if let content { share(content) }
        }
    }
}

// MARK: - Strength

/// One row per exercise: the estimated 1RM (or the bodyweight reps), the set that gave it and the gap.
private struct StrengthRecordsCard: View {
    let lines: [StrengthRecordLine]
    let window: StatsWindow
    let open: (ExerciseReference) -> Void
    let share: (ShareCardContent) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        StatsChartCard(title: String(localized: "Force", bundle: .module)) {
            if lines.isEmpty {
                StatsEmptyNote(reason: String(localized: """
                    aucun record sur les mouvements de base ni sur un exercice fait au moins 5 fois
                    """, bundle: .module))
            } else {
                VStack(spacing: 0) {
                    ForEach(lines) { line in
                        row(line)
                        if line.id != lines.last?.id {
                            Divider().overlay(PulsePalette.line)
                        }
                    }
                }
            }
        }
    }

    private func row(_ line: StrengthRecordLine) -> some View {
        Button {
            open(line.exercise)
        } label: {
            // At accessibility sizes, the exercise name takes the full width: the value and the gain move below.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(origin(line))
                        .font(.caption)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
                HStack(spacing: 12) {
                    VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                        Text(value(line))
                            .font(PulseFont.value(.headline))
                            .foregroundStyle(PulsePalette.text)
                        if let mark = mark(line) {
                            Text(mark)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(PulsePalette.gold)
                        }
                    }
                    if dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    RowChevron()
                }
            }
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StatsText.strengthRecordSpoken(line, calendar: window.calendar, today: window.today))
        .accessibilityHint(String(localized: "Ouvre la progression de l'exercice", bundle: .module))
        .accessibilityAddTraits(.isButton)
        .recordShareMenu(RecordShareCard.strength(line, calendar: window.calendar), share: share)
    }

    /// « 96 kg » for an estimated 1RM, « 14 reps » for a rep record.
    private func value(_ line: StrengthRecordLine) -> String {
        switch line.kind {
        case .repsAtWeight: String(localized: "\(Int(line.value.rounded())) reps", bundle: .module)
        default: PulseUnits.current.weight(line.value, maxFractionDigits: 1)
        }
    }

    /// « 85 kg × 5 · 28 oct. »; the date alone when the set is no longer in the history or is done at bodyweight.
    private func origin(_ line: StrengthRecordLine) -> String {
        var parts: [String] = []
        if let weight = line.weightKg, weight > 0, let reps = line.reps {
            parts.append(String(localized: "\(PulseUnits.current.weight(weight, maxFractionDigits: 2)) × \(reps)", bundle: .module))
        }
        parts.append(StatsText.shortDate(line.date, calendar: window.calendar, today: window.today))
        return parts.joined(separator: " · ")
    }

    /// « +2,5 kg » (or « +2 reps ») when the record beats the one from before the period; « nouveau » if it is the first.
    private func mark(_ line: StrengthRecordLine) -> String? {
        if let gain = line.gain, gain > 0 {
            return switch line.kind {
            case .repsAtWeight: String(localized: "+\(Int(gain.rounded())) reps", bundle: .module)
            default: "+" + PulseUnits.current.weight(gain, maxFractionDigits: 1)
            }
        }
        return line.isNew ? RecordsSection.newMark : nil
    }
}

// MARK: - Run

/// The best times over 5 km, 10 km and half marathon: the best segment of a run (Pulse track or Apple Health samples),
/// otherwise the time scaled to the average pace of the run (spec M7 §10).
private struct RunRecordsCard: View {
    let runs: [RunBest]
    let window: StatsWindow
    let share: (ShareCardContent) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        StatsChartCard(title: String(localized: "Course", bundle: .module)) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(runs) { run in
                    row(run)
                }
            }
        }
    }

    private func row(_ run: RunBest) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.title(run.distance))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = detail(run) {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !isLarge { Spacer(minLength: 8) }
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 2) {
                if let seconds = run.seconds {
                    Text(StatsText.raceTime(seconds: seconds))
                        .font(PulseFont.value(.headline))
                        .foregroundStyle(PulsePalette.text)
                    if run.isNew {
                        Text(RecordsSection.newMark)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PulsePalette.gold)
                    }
                } else {
                    Text(String(localized: "Pas encore couru", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StatsText.runRecordSpoken(run, calendar: window.calendar, today: window.today))
        .contentShape(Rectangle())
        .recordShareMenu(RecordShareCard.run(run, calendar: window.calendar), share: share)
    }

    /// « meilleur segment de la sortie du 14 sept. » when the route gave it, otherwise « allure moyenne de la sortie du 14 sept. ».
    private func detail(_ run: RunBest) -> String? {
        guard run.seconds != nil, let date = run.date else { return nil }
        let day = StatsText.shortDate(date, calendar: window.calendar, today: window.today)
        return run.isSegment
            ? String(localized: "meilleur segment de la sortie du \(day)", bundle: .module)
            : String(localized: "allure moyenne de la sortie du \(day)", bundle: .module)
    }

    static func title(_ distance: RunDistance) -> String {
        switch distance {
        case .fiveK: String(localized: "5 km", bundle: .module)
        case .tenK: String(localized: "10 km", bundle: .module)
        case .half: String(localized: "Semi-marathon", bundle: .module)
        }
    }
}

#if DEBUG
#Preview("Records, 30 jours") {
    StatsSectionPreview(period: .month) { snapshot, window in
        RecordsSection(records: snapshot.records, window: window) { _ in }
    }
}

#Preview("Records, sans historique") {
    StatsSectionPreview(withHistory: false) { snapshot, window in
        RecordsSection(records: snapshot.records, window: window) { _ in }
    }
}

#Preview("Records, accessibilité 3") {
    StatsSectionPreview(period: .month) { snapshot, window in
        RecordsSection(records: snapshot.records, window: window) { _ in }
    }
    .dynamicTypeSize(.accessibility3)
}
#endif
