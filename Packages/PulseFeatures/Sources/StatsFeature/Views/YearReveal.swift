import PulseDesignSystem
import SwiftUI

extension EnvironmentValues {
    /// Si la page du bilan qui contient la vue est celle qu'on regarde. `nil` hors de l'écran du bilan (aperçus, rendus) :
    /// tout est montré d'emblée, sans animation.
    @Entry var yearRevealActive: Bool?
}

/// L'entrée d'un morceau de page du bilan, à la manière d'un récit : quand la page arrive à l'écran, chaque morceau monte de
/// quelques points, sort du flou et apparaît, un peu après celui qui le précède (`order`). `content` reçoit l'avancée (0…1) pour
/// faire monter un chiffre, remplir une barre ou balayer la grille au même rythme. Quand la page quitte l'écran, tout revient
/// au départ pour rejouer au retour. Avec « Réduire les animations », tout est là d'emblée.
struct YearReveal<Content: View>: View {
    let order: Int
    let duration: Double
    @ViewBuilder let content: (Double) -> Content

    @Environment(\.yearRevealActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// `nil` tant que la page n'a rien joué : la vue part alors de 0 dans l'écran du bilan, de 1 ailleurs.
    @State private var progress: Double?

    init(order: Int, duration: Double = 1.1, @ViewBuilder content: @escaping (Double) -> Content) {
        self.order = order
        self.duration = duration
        self.content = content
    }

    var body: some View {
        YearRevealFrame(progress: progress ?? (active == true && !reduceMotion ? 0 : 1), content: content)
            .onChange(of: active, initial: true) { _, isActive in
                guard let isActive else { return }
                if reduceMotion {
                    progress = 1
                } else if isActive {
                    // Une courbe qui part vite et se pose lentement : les chiffres filent puis s'arrêtent.
                    withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: duration).delay(YearRevealTiming.delay(order))) {
                        progress = 1
                    }
                } else {
                    var reset = Transaction(animation: nil)
                    reset.disablesAnimations = true
                    withTransaction(reset) { progress = 0 }
                }
            }
    }
}

/// Les délais de l'entrée : un temps pour que la page se pose après le balayage, puis un morceau toutes les 90 ms.
enum YearRevealTiming {
    /// La durée d'un chiffre qui monte : plus longue qu'une entrée, pour qu'on voie les derniers chiffres se poser.
    static let countDuration = 1.6

    static func delay(_ order: Int) -> Double {
        0.12 + 0.09 * Double(max(order, 0))
    }
}

/// Le dessin d'une étape de l'entrée : animable, il redessine `content` à chaque image avec l'avancée du moment.
private struct YearRevealFrame<Content: View>: View, Animatable {
    var progress: Double
    let content: (Double) -> Content

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        content(clamped)
            .opacity(min(1, clamped * 2.5))
            .offset(y: 22 * (1 - clamped))
            .blur(radius: 8 * max(0, 1 - clamped * 1.6))
    }
}

extension View {
    /// L'entrée de la vue sur sa page du bilan, au rang `order` (voir `YearReveal`).
    func yearReveal(_ order: Int) -> some View {
        YearReveal(order: order) { _ in self }
    }
}
