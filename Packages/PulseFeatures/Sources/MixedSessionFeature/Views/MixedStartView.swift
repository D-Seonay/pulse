import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The start screen: the steps round by round, compact; a load cell on each weighted station, prefilled from the last session
/// of the day and changed with the keypad (loads are only edited here); the total run distance; « Démarrer ».
struct MixedStartView: View {
    let model: MixedModel
    let title: String
    /// The row whose load cell opened the keypad: the list brings it above the keypad, which hides the lower stations.
    @State private var editedRowID: String?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: PulseSpacing.lg) {
                    header
                    ForEach(model.startRounds) { round in
                        MixedStartRoundCard(model: model, round: round, showsRound: model.circuit.rounds > 1) { row in
                            editedRowID = row
                        }
                    }
                    MixedErrorLine(message: model.errorMessage)
                }
                .padding(PulseMetrics.spacing)
            }
            .onChange(of: editedRowID) { _, row in
                if let row { proxy.scrollTo(row, anchor: .center) }
            }
        }
        .onChange(of: model.editedStepIndex) { _, index in
            if index == nil { editedRowID = nil }
        }
        .navigationTitle(String(localized: "Séance Hyrox", bundle: .module))
        .pulseInlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Annuler", bundle: .module)) { model.cancel() }
                    .accessibilityIdentifier(MixedIdentifiers.cancelButton)
            }
        }
        .mixedActionBar(opaque: model.editedStepIndex != nil) { bottomPanel }
        .pulseScreenBackground(aura: 0.5)
        .pulseAnnounceError(model.errorMessage)
        .task { await model.loadStart() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.xs) {
            Text(title)
                .font(PulseFont.title(.title2))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let distance = model.runDistanceText {
                Text(distance)
                    .font(PulseFont.value(.title3))
                    .foregroundStyle(PulsePalette.text2)
            }
            Text(String(localized: "Touche une charge pour la changer : elle ne se modifie plus pendant la séance.", bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var bottomPanel: some View {
        if let index = model.editedStepIndex, let keypadTitle = model.keypadTitle {
            MixedLoadKeypad(title: keypadTitle, step: model.keypadStep, onKey: { key in model.press(key) },
                            onClose: { model.closeKeypad() })
                .id(index)
        } else {
            Button {
                Task { await model.start() }
            } label: {
                Text(String(localized: "Démarrer", bundle: .module))
                    .font(PulseFont.title(.title3, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: PulseMetrics.heroControl)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(model.isBusy)
            .accessibilityIdentifier(MixedIdentifiers.startButton)
        }
    }
}

/// One round of the start screen: its steps, one line each, the weighted stations with their load cell.
private struct MixedStartRoundCard: View {
    let model: MixedModel
    let round: MixedModel.StartRound
    let showsRound: Bool
    let onEditLoad: (String) -> Void

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: PulseSpacing.sm) {
                if showsRound {
                    Text(String(localized: "Tour \(round.round)", bundle: .module))
                        .pulseEyebrow()
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(round.rows) { row in
                    MixedStartRowView(model: model, row: row, onEditLoad: onEditLoad)
                        .id(row.id)
                }
            }
        }
    }
}

private struct MixedStartRowView: View {
    let model: MixedModel
    let row: MixedModel.StartRow
    let onEditLoad: (String) -> Void

    var body: some View {
        HStack(spacing: PulseSpacing.md) {
            VStack(alignment: .leading, spacing: PulseSpacing.xxs) {
                Text(row.name)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(row.target)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(PulsePalette.text2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let load = model.loadText(forStepAt: row.position.index) {
                loadCell(load)
            }
        }
        .frame(minHeight: PulseMetrics.minTapTarget)
    }

    private func loadCell(_ load: String) -> some View {
        let isEdited = model.editedStepIndex == row.position.index
        return Button {
            model.editLoad(forStepAt: row.position.index)
            onEditLoad(row.id)
        } label: {
            Text(load)
                .font(PulseFont.value(.body, weight: .semibold).monospacedDigit())
                .foregroundStyle(PulsePalette.text)
                .padding(.horizontal, PulseSpacing.md)
                .frame(minWidth: 88, minHeight: PulseMetrics.minTapTarget)
                .background(PulsePalette.surface2, in: RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
                    .strokeBorder(isEdited ? PulsePalette.ink : PulsePalette.strokeStrong, lineWidth: isEdited ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Charge, \(row.name)", bundle: .module))
        .accessibilityValue(load == "\u{2014}" ? String(localized: "Aucune", bundle: .module) : load)
        .accessibilityHint(String(localized: "Ouvre le clavier pour changer la charge", bundle: .module))
        .accessibilityIdentifier(MixedIdentifiers.loadPrefix + "\(row.position.round).\(row.position.index)")
    }
}
