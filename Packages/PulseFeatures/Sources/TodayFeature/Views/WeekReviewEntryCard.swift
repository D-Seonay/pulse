import PulseDesignSystem
import PulseServices
import SwiftUI

/// The week recap entry on the Today tab, on Sunday from 18:00 and on Monday (`WeekReviewCalendar.homeEntryWeek`):
/// « Voir le bilan » opens it, the cross hides it for this week. The choice is kept on the device.
struct WeekReviewEntry: View {
    let now: Date
    let calendar: Calendar
    let onOpen: (Date) -> Void
    /// The Monday of the last hidden week, in seconds since 1970; 0: none.
    @AppStorage("today.weekReview.dismissedWeek") private var dismissedWeek: Double = 0

    var body: some View {
        if let week = WeekReviewCalendar.homeEntryWeek(now: now, calendar: calendar),
           week.timeIntervalSince1970 != dismissedWeek {
            WeekReviewEntryCard(onOpen: { onOpen(week) }, onDismiss: { dismissedWeek = week.timeIntervalSince1970 })
        }
    }
}

/// The card: the title, a sentence, « Voir le bilan » and the cross that hides it.
struct WeekReviewEntryCard: View {
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(localized: "Bilan de la semaine", bundle: .module))
                        .pulseEyebrow(PulsePalette.text2)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button {
                        PulseHaptics.selection()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(PulsePalette.text2)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, -14)
                    .padding(.trailing, -12)
                    .accessibilityLabel(String(localized: "Masquer le bilan de la semaine", bundle: .module))
                    .accessibilityIdentifier(TodayIdentifiers.weekReviewDismiss)
                }
                Text(String(localized: "Ta semaine est prête : séances, sommeil, records.", bundle: .module))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text)
                    .fixedSize(horizontal: false, vertical: true)
                Button(String(localized: "Voir le bilan", bundle: .module), action: onOpen)
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier(TodayIdentifiers.weekReviewOpen)
            }
        }
        .accessibilityIdentifier(TodayIdentifiers.weekReview)
    }
}
