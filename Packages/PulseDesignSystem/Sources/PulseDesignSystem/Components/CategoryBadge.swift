import PulseDomain
import SwiftUI

/// Category badge: a state marker and the name, always written. The marker is full (good form), half full (fatigue) or full
/// in the signal color (overreaching), legible without color. `marker`: « Estimé », « En calibration ».
/// `onOpal` picks the tints that are legible on the halftone slab.
public struct CategoryBadge: View {
    private let category: RecoveryCategory
    private let marker: String?
    let onOpal: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(category: RecoveryCategory, marker: String? = nil, onOpal: Bool = false) {
        self.category = category
        self.marker = marker
        self.onOpal = onOpal
    }

    public var body: some View {
        let color = category.tone.color(onOpal: onOpal)
        HStack(spacing: 7) {
            StateMark(tone: category.tone, color: color)
            Text(text)
                .font(PulseFont.eyebrow)
                .textCase(.uppercase)
                .tracking(1)
                .foregroundStyle(category.tone == .critical ? color : PulsePalette.text)
                // The name and its marker are a state value: they wrap instead of being truncated.
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 9)
        .padding(.trailing, 11)
        .frame(minHeight: 26)
        .background { chrome(color: color) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    /// A capsule on one line; a rounded rectangle when the text wraps, so the corners do not crush the text.
    @ViewBuilder
    private func chrome(color: Color) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny)
                .fill(PulsePalette.opal.opacity(0.85))
                .overlay(RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny).strokeBorder(color.opacity(0.32), lineWidth: 1))
        } else {
            Capsule()
                .fill(PulsePalette.opal.opacity(0.85))
                .overlay(Capsule().strokeBorder(color.opacity(0.32), lineWidth: 1))
        }
    }

    private var text: String {
        guard let marker else { return category.localizedName }
        return "\(category.localizedName) · \(marker)"
    }
}

/// The state marker: a full dot, half full, or full in the signal color surrounded by a halo.
struct StateMark: View {
    let tone: CategoryTone
    let color: Color

    var body: some View {
        ZStack {
            Circle().strokeBorder(color, lineWidth: 1.2)
            switch tone {
            case .positive:
                Circle().fill(color)
            case .caution:
                Circle().trim(from: 0.25, to: 0.75).fill(color).rotationEffect(.degrees(-90))
            case .critical:
                Circle().fill(color).shadow(color: color, radius: 4)
            }
        }
        .frame(width: 8, height: 8)
        .accessibilityHidden(true)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 10) {
        CategoryBadge(category: .optimal)
        CategoryBadge(category: .normal, marker: "Estimé")
        CategoryBadge(category: .moderateFatigue)
        CategoryBadge(category: .overreached, marker: "En calibration")
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(PulsePalette.background)
}

#Preview("Accessibilité 3") {
    VStack(alignment: .leading, spacing: 10) {
        CategoryBadge(category: .normal, marker: "En calibration (9 nuits)")
        CategoryBadge(category: .overreached, marker: "Estimé")
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(PulsePalette.background)
    .dynamicTypeSize(.accessibility3)
}

#Preview("Sur carte opale") {
    OpalCard {
        VStack(alignment: .leading, spacing: 10) {
            CategoryBadge(category: .optimal, onOpal: true)
            CategoryBadge(category: .moderateFatigue, marker: "Estimé", onOpal: true)
            CategoryBadge(category: .overreached, onOpal: true)
        }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(PulsePalette.background)
}
