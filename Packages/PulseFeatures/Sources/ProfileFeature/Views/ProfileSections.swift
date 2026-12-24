import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

// MARK: - Tiles

/// A tile: the label, the big number and its unit; without a value, a precise sentence instead (never a zero).
private struct ProfileTileContent: Identifiable {
    let title: String
    let value: String?
    var unit: String?
    /// What VoiceOver reads in place of the value and its unit.
    var spoken: String?
    let emptyText: String

    var id: String { title }
}

/// Current streak and score of this morning, on two columns of equal height (a single column at accessibility sizes), like
/// the Stats tiles. Weight has no tile: the « Poids et corps » card, just below, already gives it.
struct ProfileTiles: View {
    let summary: ProfileSummary
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                ForEach([streakTile, scoreTile]) { ProfileTile(content: $0) }
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                ForEach([streakTile, scoreTile]) { ProfileTile(content: $0) }
            }
            // The row takes the height of the tallest tile, which the other fills (« sur 100 · Estimé » on two lines).
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var streakTile: ProfileTileContent {
        let weeks = summary.streakWeeks
        return ProfileTileContent(
            title: String(localized: "D'affilée", bundle: .module),
            value: summary.sessionsTotal > 0 ? "\(weeks)" : nil,
            unit: ProfileText.weeksUnit(weeks),
            spoken: ProfileText.weeks(weeks),
            emptyText: String(localized: "Pas encore de séance", bundle: .module))
    }

    /// A score estimated from the morning questionnaire says so, as on the home screen.
    private var scoreTile: ProfileTileContent {
        ProfileTileContent(
            title: String(localized: "Score du matin", bundle: .module),
            value: summary.morningScore.map { PulseFormat.integer($0, unit: nil) },
            unit: summary.morningScoreIsEstimated
                ? String(localized: "sur 100 · Estimé", bundle: .module)
                : String(localized: "sur 100", bundle: .module),
            spoken: summary.morningScore.map { ProfileText.morningScoreSpoken($0, isEstimated: summary.morningScoreIsEstimated) },
            emptyText: String(localized: "Pas encore de score aujourd'hui", bundle: .module))
    }
}

/// A tile: VoiceOver reads it as one sentence.
private struct ProfileTile: View {
    let content: ProfileTileContent
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At accessibility sizes, no line limit or shrinking: the title and value wrap in full.
    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        return ObsidianCard {
            VStack(alignment: .leading, spacing: 4) {
                Text(content.title)
                    .pulseEyebrow()
                    .lineLimit(isLarge ? nil : 2)
                    .minimumScaleFactor(isLarge ? 1 : 0.8)
                    .fixedSize(horizontal: false, vertical: true)
                if let value = content.value {
                    Text(value)
                        .font(PulseFont.score(size: valueSize))
                        .foregroundStyle(PulsePalette.text)
                        .lineLimit(isLarge ? nil : 1)
                        .minimumScaleFactor(isLarge ? 1 : 0.5)
                        .fixedSize(horizontal: false, vertical: true)
                    if let unit = content.unit {
                        Text(unit)
                            .font(.caption)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(content.emptyText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        ProfileText.tileSpoken(title: content.title, value: content.value, unit: content.unit, spoken: content.spoken,
                               emptyText: content.emptyText)
    }
}

// MARK: - Weight and body

/// The trend, its change over 30 days and the latest body fat; opens the Weight screen.
struct WeightCard: View {
    let trend: WeightTrend?
    /// The target weight, in kilos; nil without a goal.
    var targetWeightKg: Double?
    let calendar: Calendar
    let today: Date

    var body: some View {
        NavigationLink(value: ProfileDestination.weight) {
            ObsidianCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(String(localized: "Poids et corps", bundle: .module))
                            .pulseEyebrow(PulsePalette.text2)
                            // Wraps rather than being cut when the text grows (#356).
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        RowChevron()
                    }
                    if let trend, let current = trend.current {
                        weight(current, trend: trend)
                    } else {
                        ProfileEmptyNote(heading: String(localized: "Pas encore de pesée", bundle: .module),
                                         reason: String(localized: "ajoute une pesée ou autorise le poids dans Apple Santé",
                                                        bundle: .module))
                    }
                    if let goal = ProfileText.goalLine(target: targetWeightKg, current: trend?.current) {
                        Text(goal)
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let fat = trend?.latestBodyFat {
                        Text(String(localized: "Masse grasse \(ProfileText.bodyFat(fat, calendar: calendar, today: today))",
                                    bundle: .module))
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ProfileText.weightCardSpoken(trend: trend, targetWeightKg: targetWeightKg, calendar: calendar,
                                                             today: today))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityHint(String(localized: "Ouvre l'écran Poids", bundle: .module))
    }

    @ViewBuilder
    private func weight(_ current: Double, trend: WeightTrend) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(ProfileText.weight(current))
                .font(PulseFont.value(.title))
                .foregroundStyle(PulsePalette.text)
            Text(ProfileText.trendCaption(trend, calendar: calendar, today: today))
                .font(.caption)
                .foregroundStyle(PulsePalette.text2)
        }
        if let change = trend.change30Days {
            Text(ProfileText.weightChange(change))
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text)
        }
    }
}

// MARK: - Showcase

/// The badges earned with their date, then the next one of each family with its progress.
struct BadgeShelfSection: View {
    let shelf: BadgeShelf
    let calendar: Calendar
    let today: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseSectionHeader(String(localized: "Vitrine", bundle: .module))
            ObsidianCard {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(shelf.earned) { badge in
                        row(badge) {
                            if let earnedAt = badge.earnedAt {
                                // A checkmark besides the date: an earned badge stands out without relying on tint.
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .accessibilityHidden(true)
                                    Text(ProfileText.shortDate(earnedAt, calendar: calendar, today: today))
                                }
                                .font(.caption)
                                .foregroundStyle(PulsePalette.text2)
                            }
                        }
                    }
                    if !shelf.earned.isEmpty && !shelf.next.isEmpty {
                        Divider().overlay(PulsePalette.line)
                    }
                    ForEach(shelf.next) { badge in
                        row(badge) {
                            VStack(alignment: .leading, spacing: 4) {
                                BadgeProgressBar(progress: badge.progress)
                                Text(ProfileText.badgeProgress(badge))
                                    .font(.caption)
                                    .foregroundStyle(PulsePalette.text2)
                            }
                        }
                    }
                }
            }
        }
    }

    private func row(_ badge: Badge, @ViewBuilder detail: () -> some View) -> some View {
        HStack(alignment: .center, spacing: 12) {
            IconChip(systemName: Self.icon(badge.kind), tone: badge.earnedAt == nil ? .neutral : .inverted, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(ProfileText.badgeTitle(badge.kind))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PulsePalette.text)
                detail()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ProfileText.badgeAccessibility(badge, calendar: calendar, today: today))
    }

    private static func icon(_ kind: BadgeKind) -> String {
        switch kind {
        case .streak: "flame.fill"
        case .sessions: "dumbbell.fill"
        case .firstFullMonth: "calendar"
        }
    }
}

/// A thin bar, ink on paper: no signal color for progress.
private struct BadgeProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(PulsePalette.ink.opacity(0.1))
                Capsule().fill(PulsePalette.ink).frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

// MARK: - Links

/// Statistics (the Stats tab), Supplements, Settings and My Data, with the alert of a failed iCloud sync.
struct ProfileLinks<Leading: View>: View {
    /// An iCloud sync failing for more than a day; it replaces the detail of « Mes données ».
    var syncWarning: String?
    /// True with the pains service: the « Douleurs » row opens their history (#245).
    var offersPains = false
    let onOpenStats: () -> Void
    /// A row placed before « Statistiques », at the same pace as the others: « Ton année », when the review is coming.
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        VStack(spacing: 10) {
            leading()
            Button(action: onOpenStats) {
                PulseRow(systemImage: "chart.bar.xaxis", title: String(localized: "Statistiques", bundle: .module),
                         detail: String(localized: "Charge, biométrie, muscles, assiduité et records", bundle: .module))
            }
            .buttonStyle(PressableButtonStyle())
            link(.supplements, systemImage: "pills", title: String(localized: "Compléments", bundle: .module),
                 detail: String(localized: "Prises du jour, stock et régularité", bundle: .module))
            if offersPains {
                link(.pains, systemImage: "bandage", title: String(localized: "Douleurs", bundle: .module),
                     detail: String(localized: "Signaler une douleur, suivre son retour", bundle: .module))
            }
            link(.settings, systemImage: "gearshape", title: String(localized: "Paramètres", bundle: .module),
                 detail: String(localized: "Profil, Apple Santé, séance et notifications", bundle: .module))
            link(.myData, systemImage: "externaldrive", title: String(localized: "Mes données", bundle: .module),
                 detail: syncWarning ?? String(localized: "Stockage, export et suppression", bundle: .module))
        }
        .padding(.top, 8)
    }

    private func link(_ destination: ProfileDestination, systemImage: String, title: String, detail: String) -> some View {
        NavigationLink(value: destination) {
            PulseRow(systemImage: systemImage, title: title, detail: detail)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// An absence and its reason, in place of a number: never a zero (spec M7 §2).
struct ProfileEmptyNote: View {
    let heading: String
    let reason: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(heading)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PulsePalette.text2)
            Text(reason)
                .font(.caption)
                .foregroundStyle(PulsePalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
