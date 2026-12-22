import PulseDomain
import SwiftUI

/// Ce que VoiceOver lit d'une pilule et du groupe qui la contient. Des fonctions pures.
enum PillAccessibility {
    /// La hauteur minimale d'une pilule : la cible tactile de 44 points.
    static let minHeight: CGFloat = 44

    /// L'étiquette parlée de la pilule si elle en a une (« 3 séances par semaine »), sinon son texte visible.
    static func label(visible: String, spoken: String?) -> String {
        guard let spoken, !spoken.isEmpty else { return visible }
        return spoken
    }

    /// Le nom du groupe de pilules (la question posée) ; `nil` sans nom, le groupe n'est alors pas un conteneur.
    static func groupLabel(_ label: String?) -> String? {
        guard let label, !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return label
    }
}

private struct PillGroupModifier: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label = PillAccessibility.groupLabel(label) {
            content
                .accessibilityElement(children: .contain)
                .accessibilityLabel(label)
        } else {
            content
        }
    }
}

/// Pilules à choix unique (`.chip` de la maquette) : la sélectionnée se remplit de l'accent du thème.
/// `groupLabel` nomme le groupe pour VoiceOver (la question) ; `spokenLabel` donne à une pilule une étiquette parlée plus
/// complète que son texte (« 3 séances par semaine » pour « 3 »).
public struct ChoicePills<Value: Hashable>: View {
    private let options: [(value: Value, label: String)]
    @Binding private var selection: Value?
    private let groupLabel: String?
    private let spokenLabel: (Value) -> String?

    public init(
        options: [(value: Value, label: String)],
        selection: Binding<Value?>,
        groupLabel: String? = nil,
        spokenLabel: @escaping (Value) -> String? = { _ in nil }
    ) {
        self.options = options
        _selection = selection
        self.groupLabel = groupLabel
        self.spokenLabel = spokenLabel
    }

    public var body: some View {
        PillFlowLayout {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                PillButton(
                    label: option.label, spokenLabel: spokenLabel(option.value), isSelected: selection == option.value
                ) {
                    guard selection != option.value else { return }
                    selection = option.value
                    PulseHaptics.selection()
                }
            }
        }
        .modifier(PillGroupModifier(label: groupLabel))
    }
}

/// Pilules à choix multiple : chaque touche bascule l'appartenance à l'ensemble.
public struct MultiChoicePills<Value: Hashable>: View {
    private let options: [(value: Value, label: String)]
    @Binding private var selection: Set<Value>
    private let groupLabel: String?
    private let spokenLabel: (Value) -> String?

    public init(
        options: [(value: Value, label: String)],
        selection: Binding<Set<Value>>,
        groupLabel: String? = nil,
        spokenLabel: @escaping (Value) -> String? = { _ in nil }
    ) {
        self.options = options
        _selection = selection
        self.groupLabel = groupLabel
        self.spokenLabel = spokenLabel
    }

    public var body: some View {
        PillFlowLayout {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                PillButton(
                    label: option.label, spokenLabel: spokenLabel(option.value), isSelected: selection.contains(option.value)
                ) {
                    if selection.contains(option.value) {
                        selection.remove(option.value)
                    } else {
                        selection.insert(option.value)
                    }
                    PulseHaptics.selection()
                }
            }
        }
        .modifier(PillGroupModifier(label: groupLabel))
    }
}

/// Une échelle à choix unique : des cases de même largeur, de la pire réponse à la meilleure. La case montre un repère court
/// (« 1 » à « 5 ») ; `spokenLabel` en donne le sens à VoiceOver (« Bon »).
///
/// Sans `columns`, l'échelle tient sur une seule ligne (le check-in, cinq cases). Avec `columns`, elle passe en grille de
/// cases alignées : dix cases ne tiennent pas sur une ligne à 44 pt de large chacune. `height` vaut 44 pt par défaut, et
/// `PulseMetrics.minButtonHeight` (56) pour une saisie qui se fait en séance ou en fin d'effort, les mains moins sûres.
public struct ScalePills<Value: Hashable>: View {
    /// Une case de l'échelle : sa valeur, le repère qu'elle montre, ce que VoiceOver en dit, et l'identifiant que les tests
    /// d'interface touchent.
    public struct Option {
        public let value: Value
        public let label: String
        public let spokenLabel: String
        public let identifier: String?

        public init(value: Value, label: String, spokenLabel: String, identifier: String? = nil) {
            self.value = value
            self.label = label
            self.spokenLabel = spokenLabel
            self.identifier = identifier
        }
    }

    /// L'écart entre deux cases, dans la ligne comme d'une ligne à l'autre.
    private static var gap: CGFloat { 6 }

    private let options: [Option]
    @Binding private var selection: Value?
    private let groupLabel: String?
    private let height: CGFloat
    private let columns: Int?
    /// Vrai quand toucher la case déjà choisie compte comme un choix : le RPE d'une série, dont le choix ferme le panneau.
    private let confirmsReselection: Bool

    public init(
        options: [Option],
        selection: Binding<Value?>,
        groupLabel: String? = nil,
        height: CGFloat = PulseMetrics.minTapTarget,
        columns: Int? = nil,
        confirmsReselection: Bool = false
    ) {
        self.options = options
        _selection = selection
        self.groupLabel = groupLabel
        self.height = height
        self.columns = columns
        self.confirmsReselection = confirmsReselection
    }

    public var body: some View {
        Group {
            if let columns {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: max(1, columns)),
                          spacing: Self.gap) {
                    cells
                }
            } else {
                HStack(spacing: Self.gap) {
                    cells
                }
            }
        }
        .modifier(PillGroupModifier(label: groupLabel))
    }

    private var cells: some View {
        ForEach(options.indices, id: \.self) { index in
            let option = options[index]
            PillButton(
                label: option.label, spokenLabel: option.spokenLabel, isSelected: selection == option.value,
                fillsWidth: true, height: height, identifier: option.identifier
            ) {
                guard selection != option.value || confirmsReselection else { return }
                selection = option.value
                PulseHaptics.selection()
            }
        }
    }
}

struct PillButton: View {
    let label: String
    var spokenLabel: String?
    let isSelected: Bool
    /// Vrai dans une échelle : la pilule prend sa part de la ligne au lieu de la largeur de son texte.
    var fillsWidth = false
    /// La hauteur à l'œil : 44 pt pour une pilule de choix, plus pour une échelle de saisie en séance.
    var height: CGFloat = PillAccessibility.minHeight
    var identifier: String?
    let action: () -> Void

    var body: some View {
        // Le corps de `PillButtonStyle`, à la hauteur d'une pilule de choix : une seule pastille dans l'app.
        Button(label, action: action)
            .buttonStyle(PillButtonStyle(prominent: isSelected, height: max(height, PillAccessibility.minHeight),
                                         fillsWidth: fillsWidth, pressFeedback: false))
            .accessibilityLabel(PillAccessibility.label(visible: label, spoken: spokenLabel))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .modifier(PillIdentifierModifier(identifier: identifier))
    }
}

/// L'identifiant d'une pilule pour les tests d'interface, quand elle en a un.
private struct PillIdentifierModifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

/// Retour à la ligne automatique des pilules (`.chips.wrap`).
struct PillFlowLayout: Layout {
    var spacing: CGFloat = PulseSpacing.sm

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(width: bounds.width, subviews: subviews).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if origin.x > 0, origin.x + size.width > width {
                origin = CGPoint(x: 0, y: origin.y + rowHeight + spacing)
                rowHeight = 0
            }
            frames.append(CGRect(origin: origin, size: size))
            origin.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            usedWidth = max(usedWidth, origin.x - spacing)
        }
        return (frames, CGSize(width: usedWidth, height: origin.y + rowHeight))
    }
}

private struct ChoicePillsPreview: View {
    @State private var single: String? = "intermediate"
    @State private var multiple: Set<String> = ["knees"]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ChoicePills(
                options: [
                    ("beginner", "Je débute"), ("novice", "Moins d'un an"),
                    ("intermediate", "1 à 3 ans"), ("advanced", "Plus de 3 ans")
                ],
                selection: $single,
                groupLabel: "Ton niveau"
            )
            MultiChoicePills(
                options: [("shoulders", "Épaules"), ("lowerBack", "Lombaires"), ("knees", "Genoux"), ("wrists", "Poignets")],
                selection: $multiple,
                groupLabel: "Zones sensibles"
            )
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(PulsePalette.background)
    }
}

#Preview {
    ChoicePillsPreview()
}

#Preview("Accessibilité 3") {
    ChoicePillsPreview()
        .dynamicTypeSize(.accessibility3)
}
