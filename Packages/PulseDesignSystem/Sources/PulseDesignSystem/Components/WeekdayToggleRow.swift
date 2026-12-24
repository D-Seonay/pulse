import PulseDomain
import SwiftUI

/// A row M T W T F S S, Monday first: a selected day is a forced rest day, a dimmed pill crossed by a diagonal, like a
/// struck-out box on a calendar.
public struct WeekdayToggleRow: View {
    @Binding private var selection: Set<Weekday>

    public init(selection: Binding<Set<Weekday>>) {
        _selection = selection
    }

    /// What VoiceOver reads after the day name.
    nonisolated static func spokenValue(isRest: Bool) -> String {
        isRest
            ? String(localized: "Jour de repos", bundle: .module)
            : String(localized: "Jour d'entraînement possible", bundle: .module)
    }

    /// The name of the group of seven days.
    nonisolated static var groupLabel: String {
        String(localized: "Jours de repos imposés", bundle: .module)
    }

    public var body: some View {
        // 4 points between days: (375 - 32 - 24) / 7 = 45.6 points wide on a 375 iPhone, above 44.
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

/// The diagonal of a rest day, from the bottom left corner to the top right corner.
private struct RestStrike: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

extension Weekday {
    /// The initial shown on the button, in the app language: « L M M J V S D » in French (« M » for Tuesday as for Wednesday),
    /// « M T W T F S S » in English. It comes from the locale calendar, which tells Tuesday and Wednesday apart in each
    /// language.
    var initial: String { localizedInitial() }

    /// The day initial in the given locale (`veryShortStandaloneWeekdaySymbols`).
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

    /// The full name, read by VoiceOver.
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

#Preview("Accessibility 3") {
    WeekdayToggleRowPreview()
        .dynamicTypeSize(.accessibility3)
}
