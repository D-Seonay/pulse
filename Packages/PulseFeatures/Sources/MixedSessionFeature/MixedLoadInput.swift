import Foundation
import PulseDomain

/// The input of a station load on the start screen: the weight part of the live session's keypad buffer (`KeypadInput`, in
/// LiveSessionFeature), which this target cannot import. The load is typed in the displayed unit (kilograms or pounds) with a
/// French-style comma; `value` is in kilograms, as stored.
struct MixedLoadInput: Equatable {
    enum Key: Equatable {
        case digit(Int)
        case comma
        case delete
        case minus
        case plus
    }

    /// The −/+ result is rounded to a quarter of the displayed unit.
    static let granularity = 0.25
    static let maxIntegerDigits = 4
    static let maxDecimals = 2

    /// The exercise's increment, in kilograms.
    let increment: Double
    let units: PulseUnits
    private(set) var text = ""
    /// True right after opening and after a −/+ step: the next digit replaces the value instead of being appended.
    private var replacesOnNextKey = false

    /// Opens on `kilograms`, shown as on screen and cleared by the first digit.
    init(kilograms: Double?, increment: Double, units: PulseUnits = .current) {
        self.increment = increment
        self.units = units
        text = kilograms.map { Self.format(units.editableWeight(kilograms: $0)) } ?? ""
        replacesOnNextKey = kilograms != nil
    }

    /// The buffer in kilograms; `nil` when empty.
    var value: Double? {
        displayedValue.map { units.kilograms(displayed: $0) }
    }

    /// « 62,5 » in French, « 62.5 » in English.
    var displayedText: String {
        text.replacingOccurrences(of: ",", with: PulseLocale.current.decimalSeparator ?? ",")
    }

    /// The −/+ step in the displayed unit.
    var displayedStep: Double {
        units.displayedIncrement(kilograms: increment)
    }

    mutating func apply(_ key: Key) {
        switch key {
        case .digit(let digit): append(String(digit))
        case .comma: append(",")
        case .delete:
            replacesOnNextKey = false
            text = String(text.dropLast())
        case .minus: step(by: -displayedStep)
        case .plus: step(by: displayedStep)
        }
    }

    private var displayedValue: Double? {
        text.isEmpty ? nil : Double(text.replacingOccurrences(of: ",", with: "."))
    }

    private mutating func append(_ character: String) {
        if replacesOnNextKey {
            text = ""
            replacesOnNextKey = false
        }
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        let integer = parts.first.map(String.init) ?? ""
        let decimals = parts.count > 1 ? String(parts[1]) : nil
        if character == "," {
            guard decimals == nil else { return }
            text = (integer.isEmpty ? "0" : integer) + ","
        } else if let decimals {
            guard decimals.count < Self.maxDecimals else { return }
            text += character
        } else if integer == "0" {
            text = character
        } else if integer.count < Self.maxIntegerDigits {
            text += character
        }
    }

    private mutating func step(by delta: Double) {
        let next = max(0, (displayedValue ?? 0) + delta)
        text = Self.format((next / Self.granularity).rounded() * Self.granularity)
        replacesOnNextKey = true
    }

    /// « 67,5 », « 70 »: at most two decimals, no useless zeros.
    private static func format(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        return text.replacingOccurrences(of: ".", with: ",")
    }
}
