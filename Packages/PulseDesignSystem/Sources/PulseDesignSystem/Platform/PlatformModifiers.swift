import SwiftUI

#if os(iOS)
import AudioToolbox
import UIKit
#endif

/// Haptic feedback. No effect outside iOS, so that the package builds and tests on Mac.
///
/// The rule, to avoid vibrating twice: `.sensoryFeedback` in button styles, for the press itself
/// (`PressableButtonStyle`, `PillButtonStyle`); `PulseHaptics` for what the press produces (a selection that changes, a
/// validated set, a finished session), called from the action or the model. A choice pill therefore turns off its press
/// feedback: the selection has its own.
public enum PulseHaptics {
    @MainActor
    public static func selection() {
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    /// Light, when a value changes in a session.
    @MainActor
    public static func light() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    /// Double, when a set is validated.
    @MainActor
    public static func validation() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            generator.impactOccurred()
        }
        #endif
    }

    /// Long, at the end of rest.
    @MainActor
    public static func restEnded() {
        #if os(iOS)
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        #endif
    }

    /// Dry and short: a countdown tick, adding a set.
    @MainActor
    public static func tick() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
        #endif
    }

    /// Soft: a set unvalidated or deleted, a step back.
    @MainActor
    public static func soft() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
    }

    /// The system success, right after the double vibration of the validation: the last set of an exercise is done.
    @MainActor
    public static func success() {
        #if os(iOS)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        #endif
    }

    /// A rise of three increasingly strong taps then the success: the whole session is done.
    @MainActor
    public static func celebration() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            for intensity in [0.45, 0.7, 1.0] {
                generator.impactOccurred(intensity: intensity)
                try? await Task.sleep(for: .milliseconds(110))
            }
            try? await Task.sleep(for: .milliseconds(80))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        #endif
    }
}

public extension View {
    /// Decimal numeric keyboard for measurement fields (height, weight).
    func pulseNumericKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    /// First name entry: the `givenName` content type lets the keyboard suggest the user's first name.
    func pulseGivenNameField() -> some View {
        #if os(iOS)
        textContentType(.givenName)
        #else
        self
        #endif
    }

    /// Compact navigation title, like the onboarding screens of the mockup.
    func pulseInlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}
