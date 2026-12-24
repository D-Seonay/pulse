import PulseDomain
import SwiftUI

/// The texts of the height input in feet and inches. Pure functions.
enum ImperialHeightText {
    /// The offered feet: from 3 to 8 (the accepted height goes from 100 to 250 cm, that is 3 pi 4 po to 8 pi 2 po).
    static let feetRange = 3...8

    /// The feet of the menu, plus the stored value when it is out of range: a menu without its current choice shows nothing.
    static func feetChoices(current: Int?) -> [Int] {
        var choices = Array(feetRange)
        if let current, !feetRange.contains(current) { choices.append(current) }
        return choices.sorted()
    }

    /// « 5 pi », « 5 ft » in English.
    static func feet(_ feet: Int) -> String {
        String(localized: "\(feet) pi", bundle: .module)
    }

    /// « 11 po », « 11 in » in English.
    static func inches(_ inches: Int) -> String {
        String(localized: "\(inches) po", bundle: .module)
    }

    /// « Taille, en pieds »: the name of the first menu for VoiceOver.
    static func feetLabel(title: String) -> String {
        String(localized: "\(title), en pieds", bundle: .module)
    }

    /// « Taille, en pouces »: the name of the second menu for VoiceOver.
    static func inchesLabel(title: String) -> String {
        String(localized: "\(title), en pouces", bundle: .module)
    }

    /// « 5 pieds », or « Non renseignée » without a height.
    static func spokenFeet(_ feet: Int?) -> String {
        guard let feet else { return notSet }
        return PulseSpoken.count(feet, singular: String(localized: "pied", bundle: .module),
                                 plural: String(localized: "pieds", bundle: .module))
    }

    /// « 11 pouces ».
    static func spokenInches(_ inches: Int) -> String {
        PulseSpoken.count(inches, singular: String(localized: "pouce", bundle: .module),
                          plural: String(localized: "pouces", bundle: .module))
    }

    static var notSet: String { String(localized: "Non renseignée", bundle: .module) }
}

/// The height in feet and inches, in a region on the US or British system (issue #195): two menus, feet then inches, side
/// by side; one under the other at accessibility sizes. The height stays in centimeters: `onChange` receives the value to
/// store, `nil` when « — » clears the height. The same feet and inches as before keep the stored value
/// (`ImperialHeight.centimeters(feet:inches:replacing:)`). Without a height, the inches wait for the feet.
public struct ImperialHeightPicker: View {
    private let title: String
    private let centimeters: Double?
    private let onChange: (Double?) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `title`: the name of the field (« Taille »), said by VoiceOver before the unit of each menu.
    public init(title: String, centimeters: Double?, onChange: @escaping (Double?) -> Void) {
        self.title = title
        self.centimeters = centimeters
        self.onChange = onChange
    }

    public var body: some View {
        let height = centimeters.map(ImperialHeight.init(centimeters:))
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 4))
        layout {
            feetMenu(height)
            inchesMenu(height)
        }
    }

    private func feetMenu(_ height: ImperialHeight?) -> some View {
        Picker(selection: Binding(get: { height?.feet }, set: { feet in
            onChange(ImperialHeight.centimeters(feet: feet, inches: height?.inches, replacing: centimeters))
        })) {
            Text(verbatim: "\u{2014}").tag(Int?.none)
            ForEach(ImperialHeightText.feetChoices(current: height?.feet), id: \.self) { feet in
                Text(ImperialHeightText.feet(feet)).tag(Int?.some(feet))
            }
        } label: {
            Text(ImperialHeightText.feetLabel(title: title))
        }
        .imperialHeightMenu()
        .accessibilityLabel(ImperialHeightText.feetLabel(title: title))
        .accessibilityValue(ImperialHeightText.spokenFeet(height?.feet))
    }

    private func inchesMenu(_ height: ImperialHeight?) -> some View {
        Picker(selection: Binding(get: { height?.inches ?? 0 }, set: { inches in
            guard let height else { return }
            onChange(ImperialHeight.centimeters(feet: height.feet, inches: inches, replacing: centimeters))
        })) {
            ForEach(0..<12, id: \.self) { inches in
                Text(ImperialHeightText.inches(inches)).tag(inches)
            }
        } label: {
            Text(ImperialHeightText.inchesLabel(title: title))
        }
        .imperialHeightMenu()
        .disabled(height == nil)
        .accessibilityLabel(ImperialHeightText.inchesLabel(title: title))
        .accessibilityValue(height.map { ImperialHeightText.spokenInches($0.inches) } ?? ImperialHeightText.notSet)
    }
}

private extension View {
    /// A menu without its title (said by VoiceOver, not shown), at the 44 point touch target.
    func imperialHeightMenu() -> some View {
        pickerStyle(.menu)
            .labelsHidden()
            .tint(PulsePalette.text)
            .frame(minHeight: 44)
    }
}

#if DEBUG
#Preview("Height in feet and inches") {
    VStack(alignment: .leading, spacing: 16) {
        ImperialHeightPicker(title: "Taille", centimeters: 180) { _ in }
        ImperialHeightPicker(title: "Taille", centimeters: nil) { _ in }
    }
    .padding()
}
#endif
