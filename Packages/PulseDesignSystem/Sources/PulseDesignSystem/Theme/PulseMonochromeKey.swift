import SwiftUI

public extension EnvironmentValues {
    /// True when the system flattens colors: tinted or clear widget, Lock Screen, StandBy at night. Components then draw in
    /// foreground ink, and only shape and opacity tell apart what color used to tell apart.
    /// The widgets extension sets it from `widgetRenderingMode`; false everywhere else.
    @Entry var pulseMonochrome: Bool = false
}
