import PulseDesignSystem
import PulseDomain
import SwiftUI

/// An exercise of the session, read-only: its name and the unit of its sets, its note, then its sets.
struct SessionBlockSection: View {
    let block: SessionExerciseBlock
    /// Opens the exercise's sheet, on its progression.
    let onOpen: (ExerciseReference) -> Void

    var body: some View {
        let markers = SessionDetailModel.setMarkers(block.sets.map(\.type))
        Section {
            if let note = block.note {
                Label(note, systemImage: "note.text")
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .accessibilityLabel(String(localized: "Note : \(note)", bundle: .module))
            }
            ForEach(Array(block.sets.enumerated()), id: \.element.id) { index, set in
                SetRow(set: set, marker: markers[index])
            }
        } header: {
            Button { onOpen(block.exercise) } label: {
                BlockHeader(block: block)
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "Ouvre la progression de l'exercice", bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }
}

/// The exercise name as a title, in primary ink and without forced capitals: it is the content of the screen. The unit of the sets
/// (« kg × rép. ») is read once on the right; VoiceOver already says it in each set.
private struct BlockHeader: View {
    let block: SessionExerciseBlock

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            title
                .font(.headline)
                .foregroundStyle(PulsePalette.text)
                .accessibilityAddTraits(.isHeader)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            if let unit = block.unitText {
                Text(unit)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .lineLimit(1)
                    .layoutPriority(1)
                    .accessibilityHidden(true)
            }
        }
        .textCase(nil)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var title: some View {
        if let label = block.supersetLabel {
            Text(String(localized: "\(label) · \(block.name)", bundle: .module))
                .accessibilityLabel(String(localized: "\(block.name), super set \(label)", bundle: .module))
        } else {
            Text(block.name)
        }
    }
}

/// A set: « 70 × 5 », its type if it is not « de travail », the goal of the day (✓ reached, or a discreet « obj. 80 × 10 » when
/// missed), its RPE and the record mention.
private struct SetRow: View {
    let set: SessionSetLine
    /// « É » for a warm-up, else the set's number.
    let marker: String
    @ScaledMetric(relativeTo: .footnote) private var markerWidth: CGFloat = 22

    /// One line when it fits; otherwise the badge and the goal go under the set, which a long goal, the RPE and the trophy
    /// cut off at larger text sizes.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                markerText
                setText
                details
                Spacer(minLength: 0)
                trailing
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                markerText
                VStack(alignment: .leading, spacing: 2) {
                    setText
                    HStack(spacing: 10) { details }
                }
                Spacer(minLength: 0)
                trailing
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
    }

    private var markerText: some View {
        Text(marker)
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundStyle(PulsePalette.text2)
            .frame(width: markerWidth, alignment: .leading)
    }

    private var setText: some View {
        Text(set.text)
            .font(.body.weight(.semibold).monospacedDigit())
            .foregroundStyle(set.type == .warmup ? PulsePalette.text2 : PulsePalette.text)
    }

    /// The type badge and the goal reached or missed.
    @ViewBuilder
    private var details: some View {
        if let label = typeLabel {
            Badge(text: label, color: PulsePalette.text2)
        }
        switch set.goal {
        case .reached:
            Image(systemName: "checkmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(PulsePalette.ok)
                .accessibilityHidden(true)
        case .missed(let target, _):
            Text(String(localized: "· obj. \(target)", bundle: .module))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(PulsePalette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        case nil:
            EmptyView()
        }
    }

    /// The RPE and the record trophy, at the end of the row.
    @ViewBuilder
    private var trailing: some View {
        if let rpe = set.rpe {
            Text(String(localized: "RPE \(PulseFormat.decimal(rpe, maxFractionDigits: 1))", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
        }
        if set.isRecord {
            Image(systemName: "trophy.fill")
                .foregroundStyle(PulsePalette.gold)
                .accessibilityHidden(true)
        }
    }

    /// « Série 2, 80 kilos, 5 répétitions… »; a warm-up already says « échauffement ».
    private var spokenLabel: String {
        guard set.type != .warmup else { return TrainText.sessionSetSpoken(set) }
        return String(localized: "Série \(marker), \(TrainText.sessionSetSpoken(set))", bundle: .module)
    }

    private var typeLabel: String? {
        switch set.type {
        case .working: nil
        case .warmup: String(localized: "Échauffement", bundle: .module)
        case .drop: String(localized: "Dégressive", bundle: .module)
        case .failure: String(localized: "À l'échec", bundle: .module)
        }
    }
}
