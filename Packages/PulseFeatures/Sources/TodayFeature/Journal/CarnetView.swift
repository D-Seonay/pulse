import PulseDesignSystem
import PulseDomain
import PulseRecoveryEngine
import PulseServices
import SwiftUI

/// Le carnet (issue #140), poussé depuis la carte « Hier soir » : ce qui pèse sur la récupération, puis un jour par carte, du plus
/// récent au plus ancien. Toucher un jour ouvre sa fiche, où le journal du soir se corrige.
struct CarnetView: View {
    let model: CarnetModel
    @State private var openedDay: Date?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                TagImpactSection(impacts: model.impacts, hasLoaded: model.hasLoaded)
                PulseSectionHeader(String(localized: "Jour par jour", bundle: .module))
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.days.isEmpty {
                    emptyState
                } else {
                    ForEach(model.days) { day in
                        Button { openedDay = day.day } label: {
                            CarnetDayRow(day: day, calendar: model.calendar)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                if model.canLoadMore {
                    Button {
                        Task { await model.loadMore() }
                    } label: {
                        Text(String(localized: "Voir les 30 jours d'avant", bundle: .module))
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(model.isLoading)
                    .accessibilityIdentifier(TodayIdentifiers.carnetMore)
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable { await model.reload() }
        .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
        .pulseScreenBackground(aura: 0.5)
        .navigationTitle(String(localized: "Carnet", bundle: .module))
        .pulseInlineTitle()
        .navigationDestination(item: $openedDay) { day in
            CarnetDayView(model: model, editor: model.editor(for: day), day: day)
        }
        .task {
            if !model.hasLoaded { await model.load() }
        }
        .accessibilityIdentifier(TodayIdentifiers.carnetScreen)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.hasLoaded {
            Text(String(localized: "Rien sur les 30 derniers jours. Tes scores, tes séances et ton journal du soir s'afficheront ici.",
                        bundle: .module))
                .font(.footnote)
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            ProgressView()
                .accessibilityLabel(String(localized: "Chargement du carnet", bundle: .module))
                .frame(maxWidth: .infinity, minHeight: 120)
        }
    }
}

/// Un jour du carnet : la date, le score, les valeurs de la nuit, les séances, les tags et la note du soir.
struct CarnetDayRow: View {
    let day: CarnetDay
    let calendar: Calendar

    var body: some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(JournalText.dayTitle(day.day, calendar: calendar))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text)
                    Spacer(minLength: 8)
                    if let recovery = day.recovery {
                        CategoryBadge(category: recovery.category)
                    }
                    RowChevron()
                }
                if let recovery = day.recovery {
                    line(JournalText.score(recovery), detail: JournalText.biometry(recovery))
                } else if let checkIn = day.checkIn {
                    line(JournalText.checkIn(checkIn), detail: nil)
                }
                ForEach(day.sessions) { session in
                    Label(JournalText.session(session), systemImage: session.kind == .strength ? "dumbbell" : "figure.run")
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text)
                }
                if let tags = day.journal.flatMap({ JournalText.list($0.tags) }) {
                    Label(tags, systemImage: "moon.stars")
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.text2)
                }
                if let note = day.journal?.note {
                    Text(note)
                        .font(.footnote.italic())
                        .foregroundStyle(PulsePalette.text2)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(JournalText.spokenRow(day, calendar: calendar))
        .accessibilityAddTraits(.isButton)
    }

    private func line(_ title: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
        }
    }
}

/// « Ce qui pèse sur ta récupération » (issue #141) : par tag, les écarts nets du lendemain avec leur nombre de soirées, ou ce qu'il
/// manque pour comparer.
struct TagImpactSection: View {
    let impacts: [TagImpact]
    let hasLoaded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(String(localized: "Ce qui pèse sur ta récupération", bundle: .module))
            ObsidianCard {
                VStack(alignment: .leading, spacing: 12) {
                    if impacts.isEmpty {
                        Text(hasLoaded ? JournalText.howComparisonStarts : String(localized: "Lecture…", bundle: .module))
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        let comparable = JournalText.comparable(impacts)
                        ForEach(comparable.indices, id: \.self) { index in
                            if index > 0 { Divider().overlay(PulsePalette.line) }
                            ImpactRow(impact: comparable[index])
                        }
                        if let waiting = JournalText.shortOfEvenings(impacts) {
                            if !comparable.isEmpty { Divider().overlay(PulsePalette.line) }
                            ShortOfEveningsRow(line: waiting, spoken: JournalText.shortOfEveningsSpoken(impacts))
                        }
                    }
                    Text(String(localized: """
                        Moyennes sur les 90 derniers jours, comparées aux soirées notées sans ce tag (« Rien de particulier » \
                        compris), ou à défaut aux autres matins mesurés. Les tags « détectés » viennent de tes séances. Un lien \
                        n'est pas une cause, et ces écarts ne changent ni ton score ni tes séances.
                        """, bundle: .module))
                        .font(.caption)
                        .foregroundStyle(PulsePalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityIdentifier(TodayIdentifiers.carnetImpacts)
    }
}

/// The tags still short of evenings, gathered in one row: one line of « Alcool 7/10 · Stress 4/10 » instead of the same sentence
/// under each tag.
private struct ShortOfEveningsRow: View {
    let line: String
    let spoken: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "Pas encore assez de soirées pour comparer", bundle: .module))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text)
            Text(line)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Pas encore assez de soirées pour comparer", bundle: .module))
        .accessibilityValue(spoken)
    }
}

private struct ImpactRow: View {
    let impact: TagImpact

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(JournalText.title(impact.factor))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                Spacer(minLength: 8)
                Text(JournalText.count(impact))
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.text2)
            }
            Text(JournalText.summary(impact))
                .font(.footnote)
                .foregroundStyle(isUnfavorable ? PulsePalette.warn : PulsePalette.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// Vrai quand le plus fort écart net va dans le mauvais sens : la seule couleur de la section.
    private var isUnfavorable: Bool {
        impact.notableEffects.first?.isUnfavorable ?? false
    }
}
