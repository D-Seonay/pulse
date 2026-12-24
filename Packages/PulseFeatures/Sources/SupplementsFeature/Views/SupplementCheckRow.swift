import PulseDesignSystem
import PulseServices
import SwiftUI

/// A checkable row: name, dose and planned time, and the checkmark. Tapping the text calls `onOpen` (the detail screen),
/// tapping the checkmark calls `onToggle`. Low stock is written after the dose, in the signal color. The supplement's
/// advice reads below, small: two lines at most once the supplement is taken; VoiceOver always reads it in full.
public struct SupplementCheckRow: View {
    private let item: SupplementDueItem
    private let advice: SupplementAdvice?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let onToggle: () -> Void
    private let onOpen: (() -> Void)?
    private let onArchive: (() -> Void)?

    public init(item: SupplementDueItem, advice: SupplementAdvice? = nil, onToggle: @escaping () -> Void,
                onOpen: (() -> Void)? = nil, onArchive: (() -> Void)? = nil) {
        self.item = item
        self.advice = advice
        self.onToggle = onToggle
        self.onOpen = onOpen
        self.onArchive = onArchive
    }

    public var body: some View {
        HStack(spacing: 12) {
            if let onOpen {
                openButton(onOpen)
            } else {
                label
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(SupplementsModel.rowSpoken(item, advice: advice))
            }
            // The checkmark is a switch: its name does not change, its state reads in the value.
            Button(action: onToggle) {
                Image(systemName: item.isTaken ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(item.isTaken ? PulsePalette.text : PulsePalette.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .accessibilityHidden(true)
            }
            .buttonStyle(PressableButtonStyle())
            .sensoryFeedback(.success, trigger: item.isTaken) { _, taken in taken }
            .accessibilityLabel(item.supplement.name)
            .accessibilityValue(SupplementsModel.takenValue(item.isTaken))
            .accessibilityAddTraits(.isToggle)
            .accessibilityIdentifier(SupplementsIdentifiers.check(item.supplement.name))
        }
    }

    /// The row that opens the detail screen; « Archiver » is a named action, like the context menu.
    @ViewBuilder
    private func openButton(_ onOpen: @escaping () -> Void) -> some View {
        let button = Button(action: onOpen) { label }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel(SupplementsModel.rowSpoken(item, advice: advice))
            .accessibilityHint(String(localized: "Ouvre la fiche du complément", bundle: .module))
        if let onArchive {
            button.accessibilityAction(named: String(localized: "Archiver", bundle: .module), onArchive)
        } else {
            button
        }
    }

    private var label: some View {
        HStack(spacing: 12) {
            IconChip(systemName: "pills", size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.supplement.name)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
                    .strikethrough(item.isTaken, color: PulsePalette.muted)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                if let advice {
                    Text(advice.rowText)
                        .font(.caption)
                        .foregroundStyle(PulsePalette.muted)
                        .lineLimit(adviceLineLimit)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    /// The dose and time; with low stock, « · 4 doses restantes » follows, in the signal color.
    private var detail: AttributedString {
        var text = AttributedString(SupplementsModel.detail(item))
        guard let remaining = SupplementsModel.lowStockText(item.supplement) else { return text }
        var stock = AttributedString(remaining)
        stock.foregroundColor = PulsePalette.signal
        stock.font = .footnote.weight(.semibold)
        text.append(AttributedString(" · "))
        text.append(stock)
        return text
    }

    /// Two lines at most; at accessibility sizes, the advice of a supplement not yet taken reads in full.
    private var adviceLineLimit: Int? {
        dynamicTypeSize.isAccessibilitySize && !item.isTaken ? nil : 2
    }
}

/// The supplements « autour de la séance » of the recap (spec M5 §10), checkable. The recap reads the model with its
/// report, and hides the list when it is empty.
public struct SupplementsWorkoutChecklist: View {
    private let model: SupplementsModel

    public init(model: SupplementsModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 4) {
            ForEach(model.overview.workoutItems) { item in
                SupplementCheckRow(item: item) { Task { await model.toggle(item) } }
            }
        }
    }
}
