import PulseDesignSystem
import PulseServices
import SwiftUI

/// Une ligne cochable : nom, dose et heure prévue, et la coche. Toucher le texte appelle `onOpen` (la fiche), toucher la coche
/// appelle `onToggle`. Le stock bas s'écrit à la suite de la dose, dans la couleur de signal. Le conseil du complément se lit
/// dessous, en petit : deux lignes au plus une fois le complément pris ; VoiceOver le lit toujours en entier.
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
            // La coche est un interrupteur : son nom ne change pas, son état se lit dans la valeur.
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

    /// La ligne qui ouvre la fiche ; « Archiver » est une action nommée, comme le menu contextuel.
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

    /// La dose et l'heure ; au stock bas, « · 4 doses restantes » à la suite, dans la couleur de signal.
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

    /// Deux lignes au plus ; aux tailles d'accessibilité, le conseil d'un complément pas encore pris se lit en entier.
    private var adviceLineLimit: Int? {
        dynamicTypeSize.isAccessibilitySize && !item.isTaken ? nil : 2
    }
}

/// Les compléments « autour de la séance » du récap (spec M5 §10), cochables. Le récap lit le modèle avec son bilan, et cache
/// la liste quand elle est vide.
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
