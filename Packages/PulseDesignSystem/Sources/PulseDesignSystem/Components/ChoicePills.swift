import PulseDomain
import SwiftUI

/// What VoiceOver reads of a pill and of the group that contains it. Pure functions.
enum PillAccessibility {
    /// The minimum height of a pill: the 44 point touch target.
    static let minHeight: CGFloat = 44

    /// The pill's spoken label if it has one (« 3 séances par semaine »), otherwise its visible text.
    static func label(visible: String, spoken: String?) -> String {
        guard let spoken, !spoken.isEmpty else { return visible }
        return spoken
    }

    /// The name of the pill group (the question asked); `nil` without a name, the group is then not a container.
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

/// Single-choice pills (`.chip` of the mockup): the selected one fills with the theme accent.
/// `groupLabel` names the group for VoiceOver (the question); `spokenLabel` gives a pill a spoken label fuller than its
/// text (« 3 séances par semaine » for « 3 »).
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

/// Multiple-choice pills: each tap toggles membership in the set.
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

/// A single-choice scale: cells of equal width, from the worst answer to the best. The cell shows a short marker
/// (« 1 » to « 5 »); `spokenLabel` gives VoiceOver its meaning (« Bon »).
///
/// Without `columns`, the scale fits on a single line (the check-in, five cells). With `columns`, it becomes a grid of
/// aligned cells: ten cells do not fit on one line at 44 pt wide each. `height` is 44 pt by default, and
/// `PulseMetrics.minButtonHeight` (56) for an input made during a session or at the end of an effort, with less steady hands.
public struct ScalePills<Value: Hashable>: View {
    /// A cell of the scale: its value, the marker it shows, what VoiceOver says about it, and the identifier that the UI tests
    /// touch.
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

    /// The gap between two cells, within the line and from one line to the next.
    private static var gap: CGFloat { 6 }

    private let options: [Option]
    @Binding private var selection: Value?
    private let groupLabel: String?
    private let height: CGFloat
    private let columns: Int?
    /// True when tapping the already chosen cell counts as a choice: the RPE of a set, whose choice closes the panel.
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
    /// True in a scale: the pill takes its share of the line instead of the width of its text.
    var fillsWidth = false
    /// The visual height: 44 pt for a choice pill, more for an input scale in a live session.
    var height: CGFloat = PillAccessibility.minHeight
    var identifier: String?
    let action: () -> Void

    var body: some View {
        // The body of `PillButtonStyle`, at the height of a choice pill: a single pill in the app.
        Button(label, action: action)
            .buttonStyle(PillButtonStyle(prominent: isSelected, height: max(height, PillAccessibility.minHeight),
                                         fillsWidth: fillsWidth, pressFeedback: false))
            .accessibilityLabel(PillAccessibility.label(visible: label, spoken: spokenLabel))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .modifier(PillIdentifierModifier(identifier: identifier))
    }
}

/// The identifier of a pill for the UI tests, when it has one.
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

/// Automatic line wrapping of the pills (`.chips.wrap`). A pill wider than the line (a long label at accessibility sizes) gets
/// the line's width, so its text wraps instead of running off the screen.
struct PillFlowLayout: Layout {
    var spacing: CGFloat = PulseSpacing.sm

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(width: bounds.width, subviews: subviews).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for subview in subviews {
            let ideal = subview.sizeThatFits(.unspecified)
            let size = ideal.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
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

#Preview("Accessibility 3") {
    ChoicePillsPreview()
        .dynamicTypeSize(.accessibility3)
}
