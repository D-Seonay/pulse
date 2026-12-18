import SwiftUI

/// Le cadran de charge (ratio 7 j / 28 j) de l'écran verrouillé, gravé comme la jauge de récupération compacte : des graduations
/// sur 240° qui s'allument jusqu'au ratio, placé comme sur la barre (`LoadGaugeGeometry`), et une aiguille au ratio. Tout
/// s'écrit à l'encre du premier plan, que l'écran verrouillé teinte : la forme et l'opacité portent l'information. Le chiffre
/// se pose au centre, par l'appelant.
public struct LoadGaugeDial: View {
    private static let tickCount = 21
    private static let lineWidth: CGFloat = 2.2
    private static let tickLength: CGFloat = 0.085

    private let ratio: Double?

    /// `ratio` à `nil` : pas encore de ratio, les graduations restent éteintes et sans aiguille.
    public init(ratio: Double?) {
        self.ratio = ratio
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let length = side * Self.tickLength
            let inset = Self.lineWidth / 2
            let stroke = StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
            ZStack {
                TickRing(from: 0, to: 1, count: Self.tickCount, length: length, inset: inset)
                    .stroke(.foreground, style: stroke)
                    .opacity(0.25)
                if let ratio {
                    let fraction = LoadGaugeGeometry.fraction(ratio: ratio)
                    TickRing(from: 0, to: fraction, count: Self.tickCount, length: length, inset: inset)
                        .stroke(.foreground, style: stroke)
                    Needle(fraction: fraction, length: length * 2.1, inset: inset)
                        .stroke(.foreground, style: StrokeStyle(lineWidth: Self.lineWidth * 1.6, lineCap: .round))
                }
            }
            .frame(width: side, height: side)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

#Preview("Cadran de charge") {
    HStack(spacing: 16) {
        LoadGaugeDial(ratio: 0.6)
        LoadGaugeDial(ratio: 1.12)
        LoadGaugeDial(ratio: 1.7)
        LoadGaugeDial(ratio: nil)
    }
    .frame(height: 64)
    .foregroundStyle(.white)
    .padding()
    .background(.black)
}
