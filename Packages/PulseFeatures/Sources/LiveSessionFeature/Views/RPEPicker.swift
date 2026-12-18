import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// RPE choice by pills, 6 to 10 in steps of 0.5 (spec M4 §14.4), and « — » to clear it. Choosing closes the panel. Under the
/// title, a line says what the chosen value means in reps kept in reserve, or the whole scale with no choice; nothing for a
/// timed hold.
/// À l'ouverture, VoiceOver se place sur le titre. L'appelant plafonne sa taille de texte ; trois colonnes aux tailles
/// d'accessibilité.
struct RPEPicker: View {
    /// Les valeurs que le modèle accepte : celles des routines et de la correction d'une séance.
    static let values: [Double] = stride(from: RoutineRules.rpe.lowerBound, through: RoutineRules.rpe.upperBound,
                                         by: RoutineRules.rpeStep).map { $0 }

    let title: String
    let spokenTitle: String
    let selection: Double?
    /// False for a timed hold: a scale in reps means nothing there.
    var explainsReserve = true
    let onSelect: (Double?) -> Void
    let onClose: () -> Void
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var isTitleFocused: Bool

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: typeSize.isAccessibilitySize ? 3 : 5)
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(spokenTitle)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)
                Button(action: onClose) {
                    Image(systemName: "chevron.down")
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text2)
                        .frame(width: LiveSetRow.targetHeight, height: LiveSetRow.targetHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Fermer le choix du RPE", bundle: .module))
            }
            if explainsReserve {
                Text(Self.reserveText(for: selection))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, -8)
                    .padding(.bottom, 2)
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Self.values, id: \.self) { value in
                    pill(label: Self.label(for: value), isSelected: selection == value, spoken: Self.spokenLabel(for: value),
                         identifier: LiveSessionIdentifiers.rpePrefix + Self.label(for: value)) { onSelect(value) }
                }
                pill(label: "\u{2014}", isSelected: false, spoken: String(localized: "Effacer le RPE", bundle: .module),
                     identifier: LiveSessionIdentifiers.rpePrefix + "clear") { onSelect(nil) }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .background(PulsePalette.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spokenTitle)
        .pulseAnnounce(spokenTitle)
        .task {
            // Le panneau monte du bas : le focus attend la fin de son arrivée.
            guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
            isTitleFocused = true
        }
    }

    private func pill(label: String, isSelected: Bool, spoken: String, identifier: String,
                      action: @escaping () -> Void) -> some View {
        let palette = PulsePalette.accent(for: theme)
        return Button(action: action) {
            Text(label)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(isSelected ? Color(palette.accentInk) : PulsePalette.text)
                .frame(maxWidth: .infinity, minHeight: LiveSetRow.targetHeight)
                .background(isSelected ? Color(palette.accent) : PulsePalette.surface2, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    /// What an RPE means in reps kept in reserve: « 8 : encore 2 répétitions en réserve », « 7,5 : encore 2 à 3 répétitions en
    /// réserve », « 10 : plus aucune répétition possible ». With no choice, the whole scale.
    nonisolated static func reserveText(for value: Double?) -> String {
        guard let value else {
            return String(localized: "Répétitions encore possibles : 10 = aucune, 9 = 1, 8 = 2, 7 = 3, 6 = 4", bundle: .module)
        }
        let label = label(for: value)
        let reserve = 10 - value
        if reserve <= 0 { return String(localized: "\(label) : plus aucune répétition possible", bundle: .module) }
        if reserve < 1 { return String(localized: "\(label) : peut-être une répétition de plus", bundle: .module) }
        let low = Int(reserve.rounded(.down))
        if reserve != Double(low) {
            return String(localized: "\(label) : encore \(low) à \(low + 1) répétitions en réserve", bundle: .module)
        }
        return low == 1 ? String(localized: "\(label) : encore 1 répétition en réserve", bundle: .module)
            : String(localized: "\(label) : encore \(low) répétitions en réserve", bundle: .module)
    }

    /// « 7,5 », « 8 » : une pilule.
    nonisolated static func label(for value: Double) -> String {
        PulseFormat.decimal(value, maxFractionDigits: 1)
    }

    nonisolated static func spokenLabel(for value: Double) -> String {
        String(localized: "RPE \(label(for: value))", bundle: .module)
    }

    /// « Développé couché · Série 2 · RPE ».
    nonisolated static func title(exercise: String, setIndex: Int) -> String {
        String(localized: "\(exercise) · Série \(setIndex + 1) · RPE", bundle: .module)
    }

    /// « Développé couché, série 2, RPE » : le titre dit sans symbole.
    nonisolated static func spokenTitle(exercise: String, setIndex: Int) -> String {
        String(localized: "\(exercise), série \(setIndex + 1), RPE", bundle: .module)
    }
}
