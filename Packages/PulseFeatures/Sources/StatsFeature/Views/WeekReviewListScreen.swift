import PulseDesignSystem
import PulseServices
import SwiftUI

/// « Bilans de la semaine », poussé depuis les Stats : les huit dernières semaines (depuis le début de l'historique), calculées à
/// la volée ; toucher une semaine ouvre son bilan en feuille.
struct WeekReviewListScreen: View {
    @State private var model: WeekReviewListModel
    @State private var opened: WeekReview?

    init(model: WeekReviewListModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                Text(String(localized: "Chaque semaine du lundi au dimanche, avec les mêmes chiffres que tes statistiques.",
                            bundle: .module))
                    .font(.subheadline)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !model.reviews.isEmpty {
                    PulseListCard {
                        ForEach(model.reviews) { review in
                            row(review)
                        }
                    }
                } else if model.hasLoaded, model.errorMessage == nil {
                    Text(String(localized: "Ton premier bilan arrive dimanche soir.", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                } else if !model.hasLoaded {
                    ProgressView()
                        .accessibilityLabel(String(localized: "Chargement des bilans", bundle: .module))
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(String(localized: "Bilans de la semaine", bundle: .module))
        .pulseInlineTitle()
        .accessibilityIdentifier(StatsIdentifiers.weekReviewsList)
        .refreshable { await model.load() }
        .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
        .task { if !model.hasLoaded { await model.load() } }
        .sheet(item: $opened) { review in
            WeekReviewScreen(model: WeekReviewModel(service: model.service, weekStart: review.weekStart, calendar: model.calendar))
        }
    }

    private func row(_ review: WeekReview) -> some View {
        let title = WeekReviewText.title(weekStart: review.weekStart, calendar: model.calendar)
        let summary = WeekReviewText.summary(review)
        return Button {
            PulseHaptics.selection()
            opened = review
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(PulsePalette.text)
                        if review.isInProgress {
                            Text(WeekReviewText.inProgress)
                                .pulseEyebrow(PulsePalette.signal)
                        }
                    }
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
            }
            .pulseListRow()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(review.isInProgress ? "\(title), \(WeekReviewText.inProgress)" : title)
        .accessibilityValue(summary)
        .accessibilityHint(String(localized: "Ouvre le bilan de cette semaine", bundle: .module))
        .accessibilityAddTraits(.isButton)
    }
}

/// La ligne « Bilans de la semaine » en bas de l'onglet Stats.
struct WeekReviewsRow: View {
    let action: () -> Void

    var body: some View {
        PulseListCard { button }
    }

    private var button: some View {
        Button {
            PulseHaptics.selection()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.checkmark")
                    .foregroundStyle(PulsePalette.text2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Bilans de la semaine", bundle: .module))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                    Text(String(localized: "Les huit dernières semaines", bundle: .module))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PulsePalette.muted)
                    .accessibilityHidden(true)
            }
            .pulseListRow()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(StatsIdentifiers.weekReviewsRow)
    }
}
