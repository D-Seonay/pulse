import PulseDesignSystem
import SwiftUI
import WidgetFeature
import WidgetKit

extension View {
    /// A widget's appearance and ink, based on what the system does with it (`WidgetAppearancePolicy`).
    ///
    /// On the Home Screen in full color, set on its background, a widget takes the appearance chosen in the app (issue #185),
    /// shared through the app group: forced light or dark, or the system's for « Système ». Light as long as nothing is
    /// shared, like the app without a profile; otherwise the system's dark appearance would turn a widget black while the app stays
    /// light. Without a background (StandBy), tinted, clear or on the Lock Screen, the system keeps its appearance: the black ink
    /// of the light appearance would fall on the black of the night before (issue #329).
    ///
    /// Outside full color, `pulseMonochrome` switches the shared views and components to the foreground ink.
    func pulseAppearance(for family: WidgetFamily) -> some View {
        modifier(PulseWidgetAppearance(family: family))
    }
}

private struct PulseWidgetAppearance: ViewModifier {
    let family: WidgetFamily

    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    func body(content: Content) -> some View {
        let isFullColor = renderingMode == .fullColor
        let forced = WidgetAppearancePolicy.colorScheme(
            for: WidgetThemeStore.appGroup().readAppearance(),
            isHomeScreen: family.isHomeScreen,
            isFullColor: isFullColor,
            showsBackground: showsBackground
        )
        content
            .transformEnvironment(\.colorScheme) { scheme in
                if let forced {
                    scheme = forced
                }
            }
            .environment(\.pulseMonochrome, WidgetAppearancePolicy.isMonochrome(isFullColor: isFullColor))
    }
}

private extension WidgetFamily {
    /// The Home Screen sizes, in full color.
    var isHomeScreen: Bool {
        switch self {
        case .systemSmall, .systemMedium, .systemLarge: true
        default: false
        }
    }
}
