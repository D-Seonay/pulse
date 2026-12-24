import PulseDesignSystem
import PulseServices
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// « Rappel de photo » in the body photo options: off, every 2 weeks or every month, and the note that
/// says what the notification shows, or that notifications are off, with « Ouvrir les réglages d'iOS ». At
/// accessibility sizes, the menu moves under the title.
struct BodyPhotoReminderPicker: View {
    let model: BodyPhotosModel
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Text(PhotoText.reminderTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                    .accessibilityHidden(true)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                Picker(PhotoText.reminderTitle, selection: binding) {
                    ForEach(BodyPhotoReminderInterval.allCases, id: \.self) { interval in
                        Text(PhotoText.reminderInterval(interval)).tag(interval)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(PulsePalette.text2)
                .accessibilityLabel(PhotoText.reminderTitle)
            }
            .frame(minHeight: 44)
            Text(PhotoText.reminderNote)
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
            if model.notificationsDenied {
                Text(PhotoText.reminderNotificationsOff)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.signal)
                    .fixedSize(horizontal: false, vertical: true)
                #if canImport(UIKit)
                Button(PhotoText.openIOSSettings) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(PillButtonStyle())
                #endif
            }
        }
        // Read again on appearing and on returning from iOS settings.
        .task(id: scenePhase) {
            if scenePhase == .active { await model.refreshNotificationStatus() }
        }
    }

    private var binding: Binding<BodyPhotoReminderInterval> {
        Binding(get: { model.reminderInterval }, set: { interval in Task { await model.setReminderInterval(interval) } })
    }
}
