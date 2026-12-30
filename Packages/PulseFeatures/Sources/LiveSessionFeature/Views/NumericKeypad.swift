import PulseDesignSystem
import PulseDomain
import SwiftUI

/// The built-in numeric keypad (spec M4 §14.4), no system keyboard: digits, comma, delete, increment −/+ and
/// « Suivant ». Each key is 56 pt. The top bar says what is edited, and closes the keypad. On opening, VoiceOver
/// lands on this title; when the field changes, the new title is announced. The caller caps its text size.
struct NumericKeypad: View {
    let title: String
    let spokenTitle: String
    let field: KeypadField.Kind
    /// The exercise's increment, in kilos; the −/+ keys display it in the app's unit.
    let increment: Double
    let onKey: (KeypadInput.Key) -> Void
    let onClose: () -> Void
    @AccessibilityFocusState private var isTitleFocused: Bool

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
                .accessibilityLabel(String(localized: "Fermer le clavier", bundle: .module))
            }
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow { digit(1); digit(2); digit(3); step(-1) }
                GridRow { digit(4); digit(5); digit(6); step(1) }
                GridRow { digit(7); digit(8); digit(9); deleteKey }
                GridRow { commaKey; digit(0); nextKey.gridCellColumns(2) }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .background(PulsePalette.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spokenTitle)
        .accessibilityIdentifier(LiveSessionIdentifiers.keypad)
        .pulseAnnounce(spokenTitle)
        .task {
            // The keypad rises from the bottom: the focus waits for the end of its arrival.
            guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
            isTitleFocused = true
        }
    }

    private func digit(_ value: Int) -> some View {
        KeypadKey(label: Text("\(value)"), spoken: "\(value)", identifier: Self.identifier(for: .digit(value))) {
            onKey(.digit(value))
        }
    }

    private var commaKey: some View {
        KeypadKey(label: Text(verbatim: KeypadInput.decimalSeparator), spoken: String(localized: "Virgule", bundle: .module),
                  identifier: Self.identifier(for: .comma)) { onKey(.comma) }
            .disabled(field != .weight && field != .distance)
    }

    private var deleteKey: some View {
        KeypadKey(label: Text(Image(systemName: "delete.left")), spoken: String(localized: "Effacer", bundle: .module),
                  identifier: Self.identifier(for: .delete)) { onKey(.delete) }
    }

    private func step(_ sign: Int) -> some View {
        KeypadKey(label: Text(Self.stepText(for: field, increment: increment, sign: sign)),
                  spoken: Self.stepSpokenText(for: field, increment: increment, sign: sign),
                  identifier: Self.identifier(for: sign < 0 ? .minus : .plus)) { onKey(sign < 0 ? .minus : .plus) }
    }

    private var nextKey: some View {
        KeypadKey(label: Text(String(localized: "Suivant", bundle: .module)), spoken: String(localized: "Suivant", bundle: .module),
                  identifier: Self.identifier(for: .next), isProminent: true) { onKey(.next) }
    }
}

private struct KeypadKey: View {
    let label: Text
    let spoken: String
    let identifier: String
    var isProminent = false
    let action: () -> Void
    @Environment(\.pulseTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let palette = PulsePalette.accent(for: theme)
        Button(action: action) {
            label
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(isProminent ? Color(palette.accentInk) : PulsePalette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: LiveSetRow.targetHeight)
                .background(isProminent ? Color(palette.accent) : PulsePalette.surface2, in: shape)
                // The background alone barely stands out from the panel: the hairline gives the key its edge at 3:1.
                .overlay(shape.strokeBorder(PulsePalette.ink.opacity(isProminent ? 0 : 0.35), lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(LivePressStyle())
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(identifier)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PulseMetrics.radiusTiny, style: .continuous)
    }
}

// MARK: - Texts

extension NumericKeypad {
    /// « Développé couché · Série 2 · kg »: what the keypad edits.
    nonisolated static func title(exercise: String, setIndex: Int, field: KeypadField.Kind, loadKind: LoadKind) -> String {
        let fieldName = switch field {
        case .weight: LiveSetRow.weightColumnTitle(for: loadKind)
        case .reps: String(localized: "Répétitions", bundle: .module)
        case .duration: String(localized: "Durée", bundle: .module)
        case .distance: PulseUnits.current.distanceSymbol
        }
        return String(localized: "\(exercise) · Série \(setIndex + 1) · \(fieldName)", bundle: .module)
    }

    /// The −/+ step: the exercise's increment (in kilos) in the displayed unit for the load, 1 for reps, 5 for seconds.
    /// « +2,5 », « −1 »; « +5 » for 2.5 kg in pounds.
    nonisolated static func stepText(for field: KeypadField.Kind, increment: Double, sign: Int,
                                     units: PulseUnits = .current) -> String {
        let amount = PulseFormat.decimal(stepSize(for: field, increment: increment, units: units), maxFractionDigits: 2)
        return (sign < 0 ? "\u{2212}" : "+") + amount
    }

    /// « Retirer 2,5 kilos », « Ajouter 1 répétition », « Ajouter 5 secondes »; « Retirer 5 livres » in pounds.
    nonisolated static func stepSpokenText(for field: KeypadField.Kind, increment: Double, sign: Int,
                                           units: PulseUnits = .current) -> String {
        let size = stepSize(for: field, increment: increment, units: units)
        let amount = switch field {
        case .weight: PulseSpoken.displayedWeight(size, units: units)
        case .reps: PulseSpoken.repetitions(Int(size))
        case .duration: LiveSetRow.seconds(Int(size))
        case .distance: PulseSpoken.kilometres(units.kilometres(displayed: size), units: units)
        }
        return sign < 0 ? String(localized: "Retirer \(amount)", bundle: .module)
            : String(localized: "Ajouter \(amount)", bundle: .module)
    }

    /// « Développé couché, série 2, charge en kilos »: the keypad title, said without symbols.
    nonisolated static func spokenTitle(exercise: String, setIndex: Int, field: KeypadField.Kind, loadKind: LoadKind) -> String {
        let fieldName = switch field {
        case .weight:
            switch loadKind {
            case .external: String(localized: "charge en \(PulseSpoken.weightUnitName())", bundle: .module)
            case .bodyweight: String(localized: "lest en \(PulseSpoken.weightUnitName())", bundle: .module)
            case .assisted: String(localized: "assistance en \(PulseSpoken.weightUnitName())", bundle: .module)
            }
        case .reps: String(localized: "répétitions", bundle: .module)
        case .duration: String(localized: "durée", bundle: .module)
        case .distance: LiveSetRow.distanceSpokenTitle().lowercased(with: PulseLocale.current)
        }
        return String(localized: "\(exercise), série \(setIndex + 1), \(fieldName)", bundle: .module)
    }

    /// The field's value after a key: « 62,5 kilos » (the buffer is already in the displayed unit), « 8 répétitions »,
    /// « 45 secondes », « 62 virgule » (pending comma), « vide ».
    nonisolated static func valueAnnouncement(field: KeypadField.Kind, text: String) -> String {
        guard !text.isEmpty else { return String(localized: "vide", bundle: .module) }
        if text.hasSuffix(",") {
            return String(localized: "\(String(text.dropLast())) virgule", bundle: .module)
        }
        if field == .duration {
            return KeypadInput.durationSeconds(text).map(PulseSpoken.duration(seconds:)) ?? text
        }
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")) else { return text }
        switch field {
        case .weight: return PulseSpoken.displayedWeight(value)
        case .distance: return PulseSpoken.kilometres(PulseUnits.current.kilometres(displayed: value))
        case .reps, .duration: return PulseSpoken.repetitions(Int(value))
        }
    }

    /// What a key makes it say: the field's new value; `nil` for « Suivant » (the title changes and is announced) or a
    /// key with no effect.
    nonisolated static func keypadAnnouncement(key: KeypadInput.Key, before: String, after: String,
                                               field: KeypadField.Kind) -> String? {
        guard key != .next, before != after else { return nil }
        return valueAnnouncement(field: field, text: after)
    }

    private nonisolated static func stepSize(for field: KeypadField.Kind, increment: Double, units: PulseUnits) -> Double {
        switch field {
        case .weight: units.displayedIncrement(kilograms: increment)
        case .reps: KeypadInput.repsStep
        case .duration: KeypadInput.secondsStep
        case .distance: KeypadInput.distanceStep
        }
    }

    /// « live.key.7 », « live.key.comma »: a key's identifier.
    nonisolated static func identifier(for key: KeypadInput.Key) -> String {
        let name = switch key {
        case let .digit(value): "\(value)"
        case .comma: "comma"
        case .delete: "delete"
        case .minus: "minus"
        case .plus: "plus"
        case .next: "next"
        }
        return LiveSessionIdentifiers.keypadKeyPrefix + name
    }
}
