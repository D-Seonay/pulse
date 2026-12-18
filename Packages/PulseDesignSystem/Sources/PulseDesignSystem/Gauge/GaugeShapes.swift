import SwiftUI

/// Les graduations de `from` à `to` (parts de l'arc, 0…1), tracées vers le centre depuis le bord du cadran.
/// Animable : la lunette s'allume graduation par graduation quand `to` change. Partagée par la jauge de récupération et le cadran
/// de charge.
struct TickRing: Shape {
    var from: Double
    var to: Double
    let count: Int
    let length: CGFloat
    let inset: CGFloat

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(from, to) }
        set { from = newValue.first; to = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard count > 1 else { return path }
        let outer = max(0, min(rect.width, rect.height) / 2 - inset)
        let inner = max(0, outer - length)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        for index in 0..<count {
            let fraction = Double(index) / Double(count - 1)
            guard fraction >= from - 1e-6, fraction <= to + 1e-6 else { continue }
            let radians = GaugeGeometry.angle(for: fraction * 100).radians
            let direction = CGPoint(x: cos(radians), y: sin(radians))
            path.move(to: CGPoint(x: center.x + outer * direction.x, y: center.y + outer * direction.y))
            path.addLine(to: CGPoint(x: center.x + inner * direction.x, y: center.y + inner * direction.y))
        }
        return path
    }
}

/// L'aiguille : une graduation plus longue, à `fraction` de l'arc. Animable, elle suit l'arc.
struct Needle: Shape {
    var fraction: Double
    let length: CGFloat
    let inset: CGFloat

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let outer = max(0, min(rect.width, rect.height) / 2 - inset)
        let inner = max(0, outer - length)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radians = GaugeGeometry.angle(for: fraction * 100).radians
        var path = Path()
        path.move(to: CGPoint(x: center.x + outer * cos(radians), y: center.y + outer * sin(radians)))
        path.addLine(to: CGPoint(x: center.x + inner * cos(radians), y: center.y + inner * sin(radians)))
        return path
    }
}
