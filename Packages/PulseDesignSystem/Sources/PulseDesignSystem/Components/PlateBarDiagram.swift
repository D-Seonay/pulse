import SwiftUI

/// A loaded bar, seen from the front: the grip in the center and, on each sleeve, the plates from heaviest (against the stop)
/// to lightest. A plate's height follows its weight, as in a gym. Silent for VoiceOver: the text beside it says the plates.
public struct PlateBarDiagram: View {
    private let perSide: [Double]

    /// `perSide`: the plates on one side, from the heaviest to the lightest.
    public init(perSide: [Double]) {
        self.perSide = perSide
    }

    public var body: some View {
        Canvas { context, size in
            let ink = context.resolve(GraphicsContext.Shading.color(PulsePalette.ink))
            let midY = size.height / 2
            let center = size.width / 2
            // The thin grip at the center, the thicker sleeves on each side, where the plates go.
            let grip = size.width * 0.12
            context.fill(Path(CGRect(x: center - grip, y: midY - 2, width: 2 * grip, height: 4)),
                         with: .color(PulsePalette.ink.opacity(0.35)))
            context.fill(Path(roundedRect: CGRect(x: 0, y: midY - 4, width: center - grip, height: 8), cornerRadius: 2),
                         with: .color(PulsePalette.ink.opacity(0.3)))
            context.fill(Path(roundedRect: CGRect(x: center + grip, y: midY - 4, width: center - grip, height: 8), cornerRadius: 2),
                         with: .color(PulsePalette.ink.opacity(0.3)))
            for side in [-1.0, 1.0] {
                let collar = center + side * size.width * 0.12
                context.fill(Path(roundedRect: CGRect(x: collar - 3, y: midY - 12, width: 6, height: 24), cornerRadius: 2),
                             with: ink)
                var edge = collar + side * 4
                for plate in perSide {
                    let height = size.height * Self.heightShare(plate)
                    let width = Self.width(plate)
                    let x = side > 0 ? edge : edge - width
                    let rect = CGRect(x: x, y: midY - height / 2, width: width, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: min(3, width / 3)), with: ink)
                    // A light edge between two plates, so that they can be counted.
                    context.stroke(Path(roundedRect: rect, cornerRadius: min(3, width / 3)),
                                   with: .color(PulsePalette.page.opacity(0.7)), lineWidth: 1)
                    edge += side * (width + 1)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// The height of a plate, as a share of the view height: a 25 kg takes almost all of it, a 1.25 kg a third.
    static func heightShare(_ plateKg: Double) -> Double {
        switch plateKg {
        case 20...: 0.95
        case 15..<20: 0.82
        case 10..<15: 0.68
        case 5..<10: 0.5
        case 2.5..<5: 0.4
        default: 0.32
        }
    }

    /// The thickness of a plate, in points.
    static func width(_ plateKg: Double) -> Double {
        switch plateKg {
        case 20...: 11
        case 10..<20: 9
        case 5..<10: 7
        default: 5
        }
    }
}

#Preview {
    VStack(spacing: 24) {
        PlateBarDiagram(perSide: [25, 15])
        PlateBarDiagram(perSide: [20, 10, 5, 2.5, 1.25])
        PlateBarDiagram(perSide: [])
    }
    .frame(height: 360)
    .padding()
    .background(PulsePalette.surface)
}
