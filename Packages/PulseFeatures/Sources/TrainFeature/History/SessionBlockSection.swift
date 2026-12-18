import PulseDesignSystem
import PulseDomain
import SwiftUI

/// Un exercice de la séance, en lecture seule : son nom et l'unité de ses séries, sa note, puis ses séries.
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

/// Le nom de l'exercice en titre, à l'encre principale et sans capitales forcées : c'est le contenu de l'écran. L'unité des
/// séries (« kg × rép. ») se lit une fois à droite ; VoiceOver la dit déjà dans chaque série.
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

/// Une série : « 70 × 5 », son type s'il n'est pas « de travail », l'objectif du jour (✓ atteint, ou « obj. 80 × 10 »
/// discret quand il est manqué), son RPE et la mention de record.
private struct SetRow: View {
    let set: SessionSetLine
    /// « É » for a warm-up, else the set's number.
    let marker: String
    @ScaledMetric(relativeTo: .footnote) private var markerWidth: CGFloat = 22

    var body: some View {
        HStack(spacing: 10) {
            Text(marker)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(PulsePalette.text2)
                .frame(width: markerWidth, alignment: .leading)
            Text(set.text)
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(set.type == .warmup ? PulsePalette.text2 : PulsePalette.text)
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
            Spacer(minLength: 0)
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
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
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
