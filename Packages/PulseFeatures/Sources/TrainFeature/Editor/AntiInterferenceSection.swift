import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The three anti-interference rules (mockup `programme`), each one can be turned off (spec M6 §9): a list `Section`, in
/// the program editor and in Settings (spec M7 §15).
public struct AntiInterferenceSection: View {
    let disabled: [AntiInterferenceRule]
    let onChange: (AntiInterferenceRule, Bool) -> Void

    /// `onChange(règle, activée)` fires on each toggle.
    public init(disabled: [AntiInterferenceRule], onChange: @escaping (AntiInterferenceRule, Bool) -> Void) {
        self.disabled = disabled
        self.onChange = onChange
    }

    public var body: some View {
        Section {
            ForEach(AntiInterferenceRule.allCases, id: \.self) { rule in
                Toggle(isOn: binding(for: rule)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.title(of: rule))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PulsePalette.text)
                        Text(Self.detail(of: rule))
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(PulsePalette.ink)
                .frame(minHeight: 44)
            }
        } header: {
            Text(String(localized: "Règles anti-interférence", bundle: .module))
        } footer: {
            Text(String(localized: "Pulse déplace une séance et te dit pourquoi dans le planning. Tu peux toujours garder le jour prévu.",
                        bundle: .module))
        }
        .listRowBackground(PulsePalette.surface)
    }

    private func binding(for rule: AntiInterferenceRule) -> Binding<Bool> {
        Binding(get: { !disabled.contains(rule) }, set: { onChange(rule, $0) })
    }

    public static func title(of rule: AntiInterferenceRule) -> String {
        switch rule {
        case .noIntenseRunAfterHeavyLegs: String(localized: "Jambes lourdes, puis course intense", bundle: .module)
        case .sameDayOrdering: String(localized: "Deux séances le même jour", bundle: .module)
        case .fullRestDay: String(localized: "Un repos complet", bundle: .module)
        }
    }

    public static func detail(of rule: AntiInterferenceRule) -> String {
        switch rule {
        case .noIntenseRunAfterHeavyLegs:
            String(localized: "Pas de fractionné ni de sortie longue dans les 36 h qui suivent une séance de jambes lourde.",
                   bundle: .module)
        case .sameDayOrdering:
            String(localized: "Un rappel : au moins 6 h entre les deux, la plus technique le matin.", bundle: .module)
        case .fullRestDay:
            String(localized: "Après 7 jours sans repos et un sommeil court, le prochain jour prévu devient un repos.", bundle: .module)
        }
    }
}
