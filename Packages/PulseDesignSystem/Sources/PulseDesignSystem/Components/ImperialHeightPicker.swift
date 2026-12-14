import PulseDomain
import SwiftUI

/// Les textes de la saisie d'une taille en pieds et pouces. Des fonctions pures.
enum ImperialHeightText {
    /// Les pieds proposés : de 3 à 8 (la taille acceptée va de 100 à 250 cm, soit de 3 pi 4 po à 8 pi 2 po).
    static let feetRange = 3...8

    /// Les pieds du menu, plus la valeur stockée quand elle sort de la plage : un menu sans son choix courant n'affiche rien.
    static func feetChoices(current: Int?) -> [Int] {
        var choices = Array(feetRange)
        if let current, !feetRange.contains(current) { choices.append(current) }
        return choices.sorted()
    }

    /// « 5 pi », « 5 ft » en anglais.
    static func feet(_ feet: Int) -> String {
        String(localized: "\(feet) pi", bundle: .module)
    }

    /// « 11 po », « 11 in » en anglais.
    static func inches(_ inches: Int) -> String {
        String(localized: "\(inches) po", bundle: .module)
    }

    /// « Taille, en pieds » : le nom du premier menu pour VoiceOver.
    static func feetLabel(title: String) -> String {
        String(localized: "\(title), en pieds", bundle: .module)
    }

    /// « Taille, en pouces » : le nom du second menu pour VoiceOver.
    static func inchesLabel(title: String) -> String {
        String(localized: "\(title), en pouces", bundle: .module)
    }

    /// « 5 pieds », ou « Non renseignée » sans taille.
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

/// La taille en pieds et pouces, dans une région au système américain ou britannique (issue #195) : deux menus, les pieds puis
/// les pouces, côte à côte ; l'un sous l'autre aux tailles d'accessibilité. La taille reste en centimètres : `onChange` reçoit
/// la valeur à stocker, `nil` quand « — » efface la taille. Les mêmes pieds et pouces qu'avant gardent la valeur stockée
/// (`ImperialHeight.centimeters(feet:inches:replacing:)`). Sans taille, les pouces attendent les pieds.
public struct ImperialHeightPicker: View {
    private let title: String
    private let centimeters: Double?
    private let onChange: (Double?) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `title` : le nom du champ (« Taille »), dit par VoiceOver avant l'unité de chaque menu.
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
    /// Un menu sans son titre (dit par VoiceOver, pas affiché), à la cible tactile de 44 points.
    func imperialHeightMenu() -> some View {
        pickerStyle(.menu)
            .labelsHidden()
            .tint(PulsePalette.text)
            .frame(minHeight: 44)
    }
}

#if DEBUG
#Preview("Taille en pieds et pouces") {
    VStack(alignment: .leading, spacing: 16) {
        ImperialHeightPicker(title: "Taille", centimeters: 180) { _ in }
        ImperialHeightPicker(title: "Taille", centimeters: nil) { _ in }
    }
    .padding()
}
#endif
