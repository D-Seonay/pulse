import PulseDomain
import SwiftUI

/// Rangée L M M J V S D, lundi en premier : un jour sélectionné est un jour de repos imposé, une pastille éteinte barrée
/// d'une diagonale, comme une case rayée au calendrier.
public struct WeekdayToggleRow: View {
    @Binding private var selection: Set<Weekday>

    public init(selection: Binding<Set<Weekday>>) {
        _selection = selection
    }

    /// Ce que VoiceOver lit après le nom du jour.
    nonisolated static func spokenValue(isRest: Bool) -> String {
        isRest
            ? String(localized: "Jour de repos", bundle: .module)
            : String(localized: "Jour d'entraînement possible", bundle: .module)
    }

    /// Le nom du groupe des sept jours.
    nonisolated static var groupLabel: String {
        String(localized: "Jours de repos imposés", bundle: .module)
    }

    public var body: some View {
        // 4 points entre les jours : (375 - 32 - 24) / 7 = 45,6 points de large sur un iPhone de 375, au-dessus de 44.
        HStack(spacing: 4) {
            ForEach(Weekday.allCases, id: \.self) { day in
                let isRest = selection.contains(day)
                Button {
                    toggle(day)
                } label: {
                    Text(day.initial)
                        .font(.system(.subheadline, weight: .bold))
                        .foregroundStyle(isRest ? PulsePalette.muted : PulsePalette.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isRest ? Color.clear : PulsePalette.surface2, in: shape)
                        .overlay { shape.strokeBorder(PulsePalette.ink.opacity(isRest ? 0.3 : 0.08), lineWidth: 1) }
                        .overlay { if isRest { RestStrike().stroke(PulsePalette.muted, lineWidth: 1).clipShape(shape) } }
                        .contentShape(shape)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.localizedName)
                .accessibilityValue(Self.spokenValue(isRest: isRest))
                .accessibilityAddTraits(isRest ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.groupLabel)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
    }

    private func toggle(_ day: Weekday) {
        if selection.contains(day) {
            selection.remove(day)
        } else {
            selection.insert(day)
        }
        PulseHaptics.selection()
    }
}

/// La diagonale d'un jour de repos, du coin bas gauche au coin haut droit.
private struct RestStrike: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

extension Weekday {
    /// L'initiale affichée sur le bouton, dans la langue de l'app : « L M M J V S D » en français (« M » pour mardi comme pour
    /// mercredi), « M T W T F S S » en anglais. Elle vient du calendrier de la locale, qui distingue mardi et mercredi dans
    /// chaque langue.
    var initial: String { localizedInitial() }

    /// L'initiale du jour dans la locale donnée (`veryShortStandaloneWeekdaySymbols`).
    public func localizedInitial(locale: Locale = PulseLocale.current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let index: Int = switch self {
        case .sunday: 0
        case .monday: 1
        case .tuesday: 2
        case .wednesday: 3
        case .thursday: 4
        case .friday: 5
        case .saturday: 6
        }
        return symbols.indices.contains(index) ? symbols[index] : String(rawValue.prefix(1)).uppercased()
    }

    /// Le nom complet, lu par VoiceOver.
    var localizedName: String {
        switch self {
        case .monday: String(localized: "Lundi", bundle: .module)
        case .tuesday: String(localized: "Mardi", bundle: .module)
        case .wednesday: String(localized: "Mercredi", bundle: .module)
        case .thursday: String(localized: "Jeudi", bundle: .module)
        case .friday: String(localized: "Vendredi", bundle: .module)
        case .saturday: String(localized: "Samedi", bundle: .module)
        case .sunday: String(localized: "Dimanche", bundle: .module)
        }
    }
}

private struct WeekdayToggleRowPreview: View {
    @State private var rest: Set<Weekday> = [.sunday]

    var body: some View {
        WeekdayToggleRow(selection: $rest)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PulsePalette.background)
    }
}

#Preview {
    WeekdayToggleRowPreview()
}

#Preview("Accessibilité 3") {
    WeekdayToggleRowPreview()
        .dynamicTypeSize(.accessibility3)
}
