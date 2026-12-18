import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// La feuille du bilan de la semaine : la carte du bilan, la semaine suivante et « Partager » (image ou sticker, par les cartes
/// de partage de l'app). Ouverte par la notification du dimanche, l'entrée de l'accueil ou la liste des bilans des Stats.
public struct WeekReviewScreen: View {
    /// Gardé par la feuille : une relecture de la vue qui la présente ne recrée pas le bilan.
    @State private var model: WeekReviewModel
    @Environment(\.dismiss) private var dismiss

    public init(model: WeekReviewModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                    if let review = model.review {
                        WeekReviewCard(review: review, calendar: model.calendar)
                        if let next = review.nextWeek {
                            WeekReviewNextWeekCard(next: next, calendar: model.calendar)
                        }
                        ShareCardButton(content: model.shareContent)
                            .labelStyle(.titleAndIcon)
                            .buttonStyle(PillButtonStyle())
                            .frame(maxWidth: .infinity)
                    } else if let message = model.errorMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.bad)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(String(localized: "Réessayer", bundle: .module)) { Task { await model.load() } }
                            .buttonStyle(PillButtonStyle())
                            .disabled(model.isLoading)
                            .frame(maxWidth: .infinity)
                    } else {
                        ProgressView()
                            .accessibilityLabel(String(localized: "Préparation du bilan", bundle: .module))
                            .frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(PulseMetrics.spacing)
            }
            .pulseScreenBackground(aura: 0.5)
            .navigationTitle(WeekReviewText.eyebrow)
            .pulseInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Fermer", bundle: .module)) { dismiss() }
                }
            }
            .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
        }
        .accessibilityIdentifier(StatsIdentifiers.weekReview)
        .task { await model.load() }
    }
}

/// La carte du bilan : la dalle tramée avec les dates et la phrase d'ouverture, puis une ligne par chiffre de la semaine.
struct WeekReviewCard: View {
    let review: WeekReview
    let calendar: Calendar

    var body: some View {
        VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
            OpalCard(heat: review.score?.value) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(WeekReviewText.title(weekStart: review.weekStart, calendar: calendar))
                        .pulseEyebrow(PulsePalette.opalMuted)
                        .opalClearing()
                    Text(WeekReviewText.headline(review))
                        .font(PulseFont.title(.title, weight: .semibold))
                        .tracking(-0.4)
                        .accessibilityAddTraits(.isHeader)
                    Text(WeekReviewText.detail(review))
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.opalMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .opalClearing()
                }
                .accessibilityElement(children: .combine)
            }
            PulseListCard {
                sessionsRow
                if review.workingSets > 0 || review.tonnageKg > 0 { volumeRow }
                if review.runMeters > 0 {
                    WeekReviewRow(title: WeekReviewText.distanceTitle, value: StatsText.kilometers(meters: review.runMeters),
                                  spokenValue: StatsText.kilometersSpoken(meters: review.runMeters))
                }
                sleepRow
                scoreRow
                if review.totalRecords > 0 { recordsRow }
            }
        }
    }

    /// Musculation et course, faites sur prévues ; « 0 » quand rien n'était prévu ni fait.
    private var sessionsRow: some View {
        let tallies = [(WeekReviewText.strengthTitle, review.strength), (WeekReviewText.runTitle, review.run)]
            .filter { !$0.1.isEmpty }
        return WeekReviewRow(
            title: String(localized: "Séances", bundle: .module), value: tallies.isEmpty ? "0" : nil,
            pairs: tallies.map { ($0.0, WeekReviewText.tally($0.1)) },
            spokenValue: tallies.isEmpty
                ? StatsText.sessionCount(0)
                : tallies.map { "\($0.0), \(WeekReviewText.tallySpoken($0.1))" }.joined(separator: ". "))
    }

    private var volumeRow: some View {
        WeekReviewRow(
            title: WeekReviewText.volumeTitle,
            value: WeekReviewText.volume(sets: review.workingSets, tonnageKg: review.tonnageKg),
            details: review.topGroups.map(WeekReviewText.group),
            spokenValue: ([WeekReviewText.volumeSpoken(sets: review.workingSets, tonnageKg: review.tonnageKg)]
                          + review.topGroups.map(WeekReviewText.group)).joined(separator: ". "))
    }

    private var sleepRow: some View {
        let goal = WeekReviewText.sleepGoal(review.sleepGoalMinutes)
        guard let sleep = review.sleepMinutes else {
            return WeekReviewRow(title: WeekReviewText.sleepTitle, value: nil, details: [WeekReviewText.noSleep, goal],
                                 spokenValue: [WeekReviewText.noSleep,
                                               WeekReviewText.sleepGoalSpoken(review.sleepGoalMinutes)].joined(separator: " "))
        }
        return WeekReviewRow(
            title: WeekReviewText.sleepTitle, value: StatsText.duration(minutes: sleep),
            details: [WeekReviewText.sleepGap(average: sleep, goal: review.sleepGoalMinutes), goal],
            spokenValue: [StatsText.durationSpoken(minutes: sleep),
                          WeekReviewText.sleepGapSpoken(average: sleep, goal: review.sleepGoalMinutes),
                          WeekReviewText.sleepGoalSpoken(review.sleepGoalMinutes)].joined(separator: ", "))
    }

    private var scoreRow: some View {
        guard let score = review.score else {
            return WeekReviewRow(title: WeekReviewText.scoreTitle, value: nil, details: [WeekReviewText.noScore])
        }
        let value = PulseFormat.integer(score.value, unit: nil)
        return WeekReviewRow(
            title: WeekReviewText.scoreTitle, value: value, details: [WeekReviewText.scoreChange(review.scoreChange)],
            spokenValue: "\(value), \(WeekReviewText.scoreChangeSpoken(review.scoreChange))")
    }

    private var recordsRow: some View {
        let names = WeekReviewText.recordNames(review)
        return WeekReviewRow(
            title: WeekReviewText.recordsTitle, value: WeekReviewText.recordCount(review.totalRecords),
            details: names.isEmpty ? [] : [names.joined(separator: ", ")], valueColor: PulsePalette.gold)
    }
}

/// La semaine suivante : ses séances prévues, jour par jour, et la décharge éventuelle.
struct WeekReviewNextWeekCard: View {
    let next: WeekReviewNextWeek
    let calendar: Calendar

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(WeekReviewText.nextWeekTitle)
            PulseListCard {
                if next.days.isEmpty {
                    Text(WeekReviewText.nothingPlanned)
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                        .pulseListRow()
                }
                ForEach(next.days) { day in
                    HStack(spacing: 12) {
                        Text(WeekReviewText.weekday(day.date, calendar: calendar))
                            .font(.subheadline.monospaced())
                            .foregroundStyle(PulsePalette.text2)
                            .frame(minWidth: 44, alignment: .leading)
                        Text(day.name)
                            .font(.body)
                            .foregroundStyle(PulsePalette.text)
                        Spacer(minLength: 8)
                        Image(systemName: day.kind == .run ? "figure.run" : "dumbbell")
                            .foregroundStyle(PulsePalette.text2)
                            .accessibilityHidden(true)
                    }
                    .pulseListRow()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(PulseSpoken.weekday(day.date, calendar: calendar) + ", " + day.name)
                }
                if let deload = next.deload {
                    Label {
                        Text(WeekReviewText.deload(deload, calendar: calendar))
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "arrow.down.right").accessibilityHidden(true)
                    }
                    .font(.subheadline)
                    // Une décharge prévue n'est pas une alerte : gris, comme dans la section Charge (issue #331).
                    .foregroundStyle(PulsePalette.text2)
                    .pulseListRow()
                }
            }
        }
    }
}

/// Une ligne de la carte : le titre à gauche, la valeur à droite, puis ses précisions ; VoiceOver lit la ligne d'un trait.
struct WeekReviewRow: View {
    let title: String
    let value: String?
    var pairs: [(String, String)] = []
    var details: [String] = []
    var spokenValue: String?
    var valueColor: Color = PulsePalette.text

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .pulseEyebrow(PulsePalette.text2)
                Spacer(minLength: 8)
                if let value {
                    Text(value)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(valueColor)
                        .multilineTextAlignment(.trailing)
                }
            }
            ForEach(pairs.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline) {
                    Text(pairs[index].0)
                        .foregroundStyle(PulsePalette.text)
                    Spacer(minLength: 8)
                    Text(pairs[index].1)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(PulsePalette.text)
                }
            }
            ForEach(details, id: \.self) { detail in
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .pulseListRow()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spoken)
    }

    /// `spokenValue` remplace la valeur et les précisions quand il est donné ; sinon tout ce qui est écrit, dans l'ordre.
    private var spoken: String {
        if let spokenValue { return spokenValue }
        return ([value].compactMap { $0 } + pairs.map { "\($0.0) \($0.1)" } + details).joined(separator: ". ")
    }
}

#if DEBUG
#Preview("Bilan de la semaine") {
    @Previewable @State var model: WeekReviewModel?
    Group {
        if let model { WeekReviewScreen(model: model) }
    }
    .task {
        let stats = await StatsPreviewSupport.model()
        model = stats.weekReviewModel(weekStart: StatsPreviewSupport.day(-7, hour: 12))
    }
}
#endif
