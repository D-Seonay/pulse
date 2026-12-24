import SwiftUI

/// The app's switches: in light mode, the tint received (ink or accent, almost black); in dark mode, the lit track
/// turns to the medium gray `switchOnRGBA`, because the accent and the ink are almost white there and iOS's white knob
/// would get lost. Set at the root, it applies to all `Toggle`s, including those that carry their own `.tint`.
public struct PulseSwitchToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        PulseSwitch(configuration: configuration)
    }
}

private struct PulseSwitch: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            Toggle(configuration)
                .toggleStyle(.switch)
                .tint(Color(PulsePalette.switchOnRGBA))
        } else {
            Toggle(configuration)
                .toggleStyle(.switch)
        }
    }
}
