import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Le mois et la série (spec M6 §5, §6) : la série et ses 12 dernières semaines, puis le calendrier du mois et sa légende.
struct MonthView: View {
    @State private var model: MonthModel
    /// Une case touchée : l'appelant pousse le détail ou revient au jour dans la semaine.
    private let onSelect: (MonthDayAction) -> Void

    init(model: MonthModel, onSelect: @escaping (MonthDayAction) -> Void = { _ in }) {
        _model = State(initialValue: model)
        self.onSelect = onSelect
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                if let streak = model.streak {
                    StreakCard(streak: streak, weekText: model.currentWeekText)
                }
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                }
                PulseTipView { MonthDayTip() }
                calendar
                legend
            }
            .padding(PulseMetrics.spacing)
        }
        .pulseScreenBackground(aura: 0.4)
        .navigationTitle(String(localized: "Mois et régularité", bundle: .module))
        .pulseInlineTitle()
        .pulseAnnounceError(model.errorMessage)
        .task { await model.load() }
        .onAppear { MonthDayTip.isEligible = model.hasSelectableDay }
        .onChange(of: model.hasSelectableDay) { MonthDayTip.isEligible = model.hasSelectableDay }
        // Le paramètre garde sa valeur tout le lancement : l'écran quitté, l'astuce n'est plus éligible.
        .onDisappear { MonthDayTip.isEligible = false }
    }

    private var calendar: some View {
        ObsidianCard {
            VStack(spacing: PulseSpacing.md) {
                HStack {
                    Button { Task { await model.show(offset: -1) } } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44)
                    }
                    .disabled(!model.canGoBack)
                    .accessibilityLabel(String(localized: "Mois précédent", bundle: .module))
                    .accessibilityIdentifier(PlanningIdentifiers.monthPrevious)
                    Spacer()
                    Text(model.title.capitalized)
                        .font(.headline)
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { Task { await model.show(offset: 1) } } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 44)
                    }
                    .disabled(!model.canGoForward)
                    .accessibilityLabel(String(localized: "Mois suivant", bundle: .module))
                    .accessibilityIdentifier(PlanningIdentifiers.monthNext)
                }
                .foregroundStyle(PulsePalette.text)
                // Sans espace entre les colonnes, chaque case fait au moins 44 pt de large, même sur l'iPhone le plus étroit.
                Grid(horizontalSpacing: 0, verticalSpacing: 6) {
                    GridRow {
                        ForEach(Array(model.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                            Text(symbol)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(PulsePalette.muted)
                                .frame(maxWidth: .infinity)
                                .accessibilityHidden(true)
                        }
                    }
                    ForEach(Array((model.grid?.weeks ?? []).enumerated()), id: \.offset) { _, week in
                        GridRow {
                            ForEach(week) { day in
                                dayCell(day)
                            }
                        }
                    }
                }
                // Sept colonnes : au-delà de `accessibility1`, les numéros ne tiendraient plus dans leur case. VoiceOver dit
                // chaque jour en entier.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
    }

    /// Une case : un bouton quand le jour a quelque chose à ouvrir, sinon une simple étiquette lue par VoiceOver.
    @ViewBuilder
    private func dayCell(_ day: MonthDay) -> some View {
        let cell = MonthDayCell(day: day, number: model.number(of: day))
        if let action = model.action(for: day) {
            Button {
                // Une case touchée : le geste est connu, l'astuce ne se montre plus (issue #100).
                PlanningTips.dayOpened()
                onSelect(action)
            } label: { cell.contentShape(Rectangle()) }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(model.accessibilityText(of: day))
                .accessibilityHint(model.accessibilityHint(of: action))
                .accessibilityIdentifier(PlanningIdentifiers.monthDayPrefix + model.number(of: day))
        } else {
            cell
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.accessibilityText(of: day))
        }
    }

    /// Les trois marques sur une ligne ; l'une sous l'autre quand elles ne tiennent pas.
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PulseSpacing.lg) { legendItems }
            VStack(alignment: .leading, spacing: PulseSpacing.sm) { legendItems }
        }
        .font(.caption)
        .foregroundStyle(PulsePalette.text2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var legendItems: some View {
        legendItem(String(localized: "Séance validée", bundle: .module)) {
            Circle().fill(PulsePalette.ink).frame(width: 10, height: 10)
        }
        legendItem(String(localized: "Prévue", bundle: .module)) {
            Circle().strokeBorder(PulsePalette.ink, lineWidth: 1).frame(width: 10, height: 10)
        }
        legendItem(String(localized: "Deux séances ou record", bundle: .module)) {
            Circle().fill(PulsePalette.gold).frame(width: 5, height: 5)
        }
    }

    private func legendItem(_ text: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 6) {
            mark()
            Text(text)
        }
    }
}

/// Un jour du calendrier : le numéro toujours lisible, sur une pastille pleine quand une séance est faite, creuse quand une est
/// prévue, cercle pour aujourd'hui. Dessous, la petite icône de la discipline et le point doré de deux séances ou d'un record.
private struct MonthDayCell: View {
    let day: MonthDay
    let number: String
    /// La pastille grandit avec le numéro, jusqu'à 38 pt : 44 avec le cercle d'aujourd'hui, la largeur d'une colonne.
    @ScaledMetric(relativeTo: .footnote) private var disc: CGFloat = 34

    var body: some View {
        VStack(spacing: PulseSpacing.xxs) {
            ZStack {
                if !day.done.isEmpty {
                    Circle().fill(PulsePalette.ink)
                } else if day.planned != nil {
                    Circle().strokeBorder(PulsePalette.ink.opacity(0.45), lineWidth: 1)
                }
                Text(number)
                    .font(.footnote.monospacedDigit())
                    .fontWeight(day.done.isEmpty ? .regular : .semibold)
                    .foregroundStyle(numberColor)
                if day.isToday {
                    Circle().strokeBorder(PulsePalette.ink, lineWidth: 1.5).padding(-3)
                }
            }
            .frame(width: min(disc, 38), height: min(disc, 38))
            HStack(spacing: PulseSpacing.xxs) {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption2.weight(.semibold))
                        .imageScale(.small)
                        .foregroundStyle(PulsePalette.text2)
                }
                if day.hasMark {
                    Circle().fill(PulsePalette.gold).frame(width: 5, height: 5)
                }
            }
            .frame(minHeight: 5)
        }
        .opacity(day.isInMonth ? 1 : 0.35)
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    private var numberColor: Color {
        if !day.done.isEmpty { return PulsePalette.page }
        return day.isInMonth ? PulsePalette.text : PulsePalette.muted
    }

    /// La discipline faite, sinon l'icône neutre d'un autre entraînement d'Apple Santé, sinon la discipline prévue ; `nil` un
    /// jour sans rien.
    private var icon: String? {
        if let kind = day.done.first { return PlanningText.icon(of: kind) }
        if day.hasActivity { return PlanningText.activityIcon }
        return day.planned.map { PlanningText.icon(of: $0) }
    }
}

/// La série : la flamme et son compteur, la semaine en cours, et les 12 dernières semaines (coche réussie, cercle vide ratée,
/// anneau de progression pour la semaine en cours).
struct StreakCard: View {
    let streak: StreakSummary
    let weekText: String
    /// Le grand chiffre suit Dynamic Type, comme les tuiles des statistiques.
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 52
    /// La marque d'une semaine suit Dynamic Type, plafonnée à 24 pt : les douze marques tiennent encore sur une ligne.
    @ScaledMetric(relativeTo: .title3) private var scaledMarkSize: CGFloat = 20
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var markSize: CGFloat { min(scaledMarkSize, 24) }

    var body: some View {
        OpalCard {
            VStack(alignment: .leading, spacing: 14) {
                counter
                    .accessibilityElement(children: .combine)
                Text(weekText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.opalInk)
                    .opalClearing()
                HStack(spacing: 0) {
                    ForEach(streak.weeks) { week in
                        mark(week)
                            .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(pillarText)
                Text(String(localized: "Une semaine est réussie quand tu fais toutes les séances prévues, courses comprises.",
                            bundle: .module))
                    .font(.caption)
                    .foregroundStyle(PulsePalette.opalMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .opalClearing()
            }
        }
    }

    /// La flamme, le compteur et « semaines d'affilée » sur une ligne ; en colonne aux tailles d'accessibilité.
    private var counter: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return layout {
            Image(systemName: "flame.fill")
                .font(.title2)
                .foregroundStyle(streak.streak > 0 ? PulsePalette.opalInk : PulsePalette.opalMuted)
                .accessibilityHidden(true)
            Text("\(streak.streak)")
                .font(PulseFont.score(size: scoreSize))
                .foregroundStyle(PulsePalette.opalInk)
            Text(PlanningText.weeksInARow(streak.streak))
                .font(.subheadline)
                .foregroundStyle(PulsePalette.opalMuted)
        }
    }

    @ViewBuilder
    private func mark(_ week: StreakWeek) -> some View {
        if week.isCurrent && !week.isSuccess && !week.isPaused {
            ZStack {
                Circle().stroke(PulsePalette.opalMuted, lineWidth: 3)
                Circle().trim(from: 0, to: week.progress)
                    .stroke(PulsePalette.opalInk, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: markSize, height: markSize)
        } else if week.isSuccess {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: markSize))
                .foregroundStyle(PulsePalette.opalInk)
        } else if week.isPaused {
            // A week of a training break: neither a success nor a miss.
            Image(systemName: "pause.circle")
                .font(.system(size: 20))
                .foregroundStyle(PulsePalette.opalMuted)
        } else {
            Circle().strokeBorder(PulsePalette.opalMuted, lineWidth: 1.5).frame(width: markSize, height: markSize)
        }
    }

    private var pillarText: String {
        PlanningText.pillarText(successes: streak.weeks.filter(\.isSuccess).count, total: streak.weeks.count)
    }
}
