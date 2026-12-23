import Foundation
import PulseDomain
import PulseServices

/// The input of the built-in numeric keypad (spec M4 §14.4): a text buffer in the French style, with no system keyboard. A pure
/// machine: each key returns the buffer value, `nil` when it is empty.
///
/// A duration is typed like on a timer (issue #153): digits enter from the right and the « : » places itself, 1, 3 then 0 give
/// « 1:30 », that is 90 seconds. The last two digits are the seconds: « 0:90 » is 90 seconds.
///
/// A load is typed in the displayed unit (kilograms or pounds, `units`): the buffer, the −/+ step and the rounding are in that unit,
/// the returned value is in kilograms, as it is stored.
public struct KeypadInput: Sendable, Equatable {
    public enum Key: Sendable, Equatable {
        case digit(Int)
        case comma
        case delete
        case minus
        case plus
        /// « Suivant » does not change the buffer: the session model moves the field.
        case next
    }

    /// The load step is rounded to a quarter of the displayed unit (quarter kilo, quarter pound).
    static let weightGranularity = 0.25
    static let repsStep = 1.0
    static let secondsStep = 5.0
    /// The −/+ step of a distance: a tenth of a kilometer (or of a mile).
    static let distanceStep = 0.1
    /// A duration fits in four digits: 99:59 at most.
    static let durationDigits = 4

    public let field: KeypadField.Kind
    /// The exercise increment, in kilograms.
    public let increment: Double
    /// The input units: the load is typed in kilograms or pounds.
    public let units: PulseUnits
    public private(set) var text = ""
    /// True right after `start(with:)` and a −/+ step: the next digit replaces the value instead of being appended.
    private var replacesOnNextKey = false

    public init(field: KeypadField.Kind, increment: Double, units: PulseUnits = .current) {
        self.field = field
        self.increment = increment
        self.units = units
    }

    /// Opens the field on its current value (in kilograms for a load), which is cleared at the first digit. A load is displayed in the
    /// input unit, rounded as on screen: 61.23 kg opens on « 135 » in pounds.
    public mutating func start(with value: Double?) {
        let shown: Double? = switch field {
        case .weight: value.map { units.editableWeight(kilograms: $0) }
        case .distance: value.map { (units.displayedDistance(meters: $0) * 100).rounded() / 100 }
        case .reps, .duration: value
        }
        text = shown.map(display) ?? ""
        replacesOnNextKey = value != nil
    }

    /// The −/+ step in the displayed unit: the exercise increment converted (`PulseUnits.displayedIncrement`), one rep, five seconds.
    public var displayedStep: Double {
        stepSize
    }

    /// Applies the key and returns the buffer value, in kilograms for a load.
    @discardableResult
    public mutating func apply(_ key: Key) -> Double? {
        switch key {
        case let .digit(digit):
            append(String(digit))
        case .comma:
            append(",")
        case .delete:
            replacesOnNextKey = false
            text = field == .duration ? Self.masked(String(Self.digits(of: text).dropLast())) : String(text.dropLast())
        case .minus:
            step(by: -stepSize)
        case .plus:
            step(by: stepSize)
        case .next:
            break
        }
        return value
    }

    /// The buffer value; `nil` if empty. For a duration, in seconds; for a load, in kilograms; for a distance, in meters.
    public var value: Double? {
        guard let displayed = displayedValue else { return nil }
        switch field {
        case .weight: return units.kilograms(displayed: displayed)
        case .distance: return units.meters(displayed: displayed)
        case .reps, .duration: return displayed
        }
    }

    /// The buffer value as typed: a load in the displayed unit.
    public var displayedValue: Double? {
        if field == .duration { return Self.durationSeconds(text).map(Double.init) }
        return text.isEmpty ? nil : Double(text.replacingOccurrences(of: ",", with: "."))
    }

    /// « 1:30 » for 90 seconds, « 0:05 » for 5: minutes, then seconds on two digits, like « Précédent » and « Dernière fois »
    /// (`SetDurationText`).
    public static func durationText(seconds: Int) -> String {
        SetDurationText.clock(seconds: seconds)
    }

    /// The seconds of a typed duration: « 1:30 » and « 0:90 » give 90, « 45 » gives 45; `nil` if empty or unreadable.
    public static func durationSeconds(_ text: String) -> Int? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        switch parts.count {
        case 1: return Int(text)
        case 2:
            guard let minutes = Int(parts[0]), let seconds = Int(parts[1]) else { return nil }
            return minutes * 60 + seconds
        default: return nil
        }
    }

    /// The digits of a typed duration, without the « : » or leading zeros: « 1:30 » → « 130 ».
    private static func digits(of text: String) -> String {
        String(text.filter(\.isNumber).drop { $0 == "0" })
    }

    /// The digits of a duration, formatted as a timer: « 130 » → « 1:30 », « 5 » → « 0:05 », nothing → empty.
    private static func masked(_ digits: String) -> String {
        guard let number = Int(digits) else { return "" }
        return "\(number / 100):" + String(format: "%02d", number % 100)
    }

    private var stepSize: Double {
        switch field {
        case .weight: units.displayedIncrement(kilograms: increment)
        case .reps: Self.repsStep
        case .duration: Self.secondsStep
        case .distance: Self.distanceStep
        }
    }

    private var maxIntegerDigits: Int {
        switch field {
        case .weight: 4
        case .reps, .distance: 3
        case .duration: Self.durationDigits
        }
    }

    private var maxDecimals: Int { field == .weight || field == .distance ? 2 : 0 }

    private mutating func append(_ character: String) {
        // A refused comma does not touch the buffer: it does not erase the value waiting to be replaced.
        if character == ",", maxDecimals == 0 { return }
        if replacesOnNextKey {
            text = ""
            replacesOnNextKey = false
        }
        if field == .duration {
            let digits = String((Self.digits(of: text) + character).drop { $0 == "0" })
            if digits.count <= Self.durationDigits { text = Self.masked(digits) }
            return
        }
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        let integer = parts.first.map(String.init) ?? ""
        let decimals = parts.count > 1 ? String(parts[1]) : nil
        if character == "," {
            guard decimals == nil else { return }
            text = (integer.isEmpty ? "0" : integer) + ","
        } else if let decimals {
            guard decimals.count < maxDecimals else { return }
            text += character
        } else if integer == "0" {
            text = character
        } else if integer.count < maxIntegerDigits {
            text += character
        }
    }

    private mutating func step(by delta: Double) {
        var next = max(0, (displayedValue ?? 0) + delta)
        if field == .weight { next = (next / Self.weightGranularity).rounded() * Self.weightGranularity }
        if field == .distance { next = (next * 100).rounded() / 100 }
        text = display(next)
        replacesOnNextKey = true
    }

    /// A value as the field displays it: « 1:30 » for a duration, « 67,5 » otherwise.
    private func display(_ value: Double) -> String {
        field == .duration ? Self.durationText(seconds: Int(value.rounded())) : Self.format(value)
    }

    /// The buffer as displayed: the buffer's comma becomes the decimal separator of the app language (« 67.5 » in English). The buffer
    /// keeps the comma, whatever the language.
    public static func displayed(_ text: String) -> String {
        text.replacingOccurrences(of: ",", with: decimalSeparator)
    }

    /// The decimal separator of the app language: « , » in French, « . » in English.
    public static var decimalSeparator: String {
        PulseLocale.current.decimalSeparator ?? ","
    }

    /// « 67,5 », « 70 »: at most two decimals, no useless zeros.
    private static func format(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        return text.replacingOccurrences(of: ".", with: ",")
    }
}
