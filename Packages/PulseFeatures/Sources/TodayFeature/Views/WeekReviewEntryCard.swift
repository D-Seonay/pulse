import PulseDesignSystem
import PulseServices
import SwiftUI

/// L'entrée du bilan de la semaine sur l'accueil, le dimanche à partir de 18 h et le lundi (`WeekReviewCalendar.homeEntryWeek`) :
/// « Voir le bilan » l'ouvre, la croix la masque pour cette semaine. Le choix est gardé sur l'appareil.
struct WeekReviewEntry: View {
    let now: Date
    let calendar: Calendar
    let onOpen: (Date) -> Void
    /// Le lundi de la dernière semaine masquée, en secondes depuis 1970 ; 0 : aucune.
    @AppStorage("today.weekReview.dismissedWeek") private var dismissedWeek: Double = 0

    var body: some View {
        if let week = WeekReviewCalendar.homeEntryWeek(now: now, calendar: calendar),
           week.timeIntervalSince1970 != dismissedWeek {
            WeekReviewEntryCard(onOpen: { onOpen(week) }, onDismiss: { dismissedWeek = week.timeIntervalSince1970 })
        }
    }
}

/// La carte : le titre, une phrase, « Voir le bilan » et la croix qui la masque.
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
