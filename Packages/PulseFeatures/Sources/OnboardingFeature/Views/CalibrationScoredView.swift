import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI
import TrainFeature

/// The first score: a « N nuits analysées » pill, gauge, category, baseline, notification switch, then the optional Hevy
/// history import.
struct ScoredView: View {
    @Bindable var model: OnboardingModel
    let recovery: DailyRecovery
    let baseline: BaselineSummary
    @Environment(\.pulseTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var importsHevy = false

    var body: some View {
        OnboardingScreen(errorMessage: model.errorMessage) {
            scoreHeader
            if let preview = OnboardingCopy.todayPreview(plan: model.todayPlan, recovery: recovery) { todayCard(preview) }
            baselineSection
            notificationCard
            if let train = model.environment.train { hevyImport(train) }
        } footer: {
            OnboardingButton(
                title: String(localized: "Voir ma séance du jour", bundle: .module),
                identifier: OnboardingIdentifiers.calibrationFinish, style: PrimaryButtonStyle()
            ) { await model.finish() }
        }
        // The score replaces the reading: VoiceOver focus would have stayed on an element that is gone.
        .pulseAnnounceOnce(
            OnboardingCopy.scoreReadyAnnouncement(recovery: recovery), id: recovery.id, announcesOnAppear: true)
    }

    // MARK: - Score

    private var scoreHeader: some View {
        VStack(spacing: 8) {
            if baseline.nightsAnalyzed > 0 { nightsPill }
            // The title, gauge, category and status pill say a single value: one element, carried by the gauge.
            Text(String(localized: "Ta récupération ce matin", bundle: .module))
                .font(.subheadline)
                .foregroundStyle(PulsePalette.text2)
                .padding(.top, 10)
                .accessibilityHidden(true)
            RecoveryGauge(
                score: recovery.score, category: recovery.category, style: .large, cardColor: PulsePalette.background,
                accessibilityLabel: OnboardingCopy.scoreAccessibility(recovery: recovery))
                .foregroundStyle(PulsePalette.text)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityIdentifier(OnboardingIdentifiers.calibrationScore)
            Text(recovery.category.localizedName)
                .font(.system(.body, weight: .bold))
                .foregroundStyle(recovery.category.tone.color(onOpal: false))
                .accessibilityHidden(true)
            if let marker = OnboardingCopy.marker(for: recovery) {
                Text(marker)
                    .font(.system(.caption, weight: .semibold))
                    .foregroundStyle(PulsePalette.text2)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 24)
                    .background(PulsePalette.surface2, in: Capsule())
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }

    private var nightsPill: some View {
        let tone = PulsePalette.ok
        return Label(String(localized: "\(baseline.nightsAnalyzed) nuits analysées", bundle: .module), systemImage: "checkmark")
            .font(.system(.caption, weight: .semibold))
            .foregroundStyle(tone)
            .padding(.horizontal, 10)
            .frame(minHeight: 24)
            .background(PulsePalette.okSoft, in: Capsule())
    }

    // MARK: - Today

    /// What the score changes in today's session: the promise of the welcome screen, kept from the first morning.
    private func todayCard(_ preview: TodayPreview) -> some View {
        ObsidianCard {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "Aujourd'hui", bundle: .module))
                    .pulseEyebrow()
                    .padding(.bottom, 2)
                Text(preview.title)
                    .font(.headline)
                    .foregroundStyle(PulsePalette.text)
                ForEach(preview.lines, id: \.self) { line in
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(PulsePalette.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Baseline

    @ViewBuilder
    private var baselineSection: some View {
        let rows = BaselineRow.rows(from: baseline, recovery: recovery)
        VStack(alignment: .leading, spacing: 12) {
            if !rows.isEmpty {
                ObsidianCard {
                    VStack(alignment: .leading, spacing: 0) {
                        OnboardingSectionTitle(String(localized: "Ta ligne de base", bundle: .module))
                            .padding(.bottom, 6)
                        ForEach(rows.indices, id: \.self) { index in
                            baselineRow(rows[index])
                        }
                    }
                }
            }
            if let note = note(rows: rows) {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(PulsePalette.muted)
            }
        }
    }

    /// No row: an estimate. HRV waiting for its baseline: no sentence comparing it to the last 14 nights.
    private func note(rows: [BaselineRow]) -> String? {
        if rows.isEmpty { return Self.estimateNote }
        return rows.contains(where: \.isPending) ? nil : Self.baselineNote
    }

    /// Title, value and deviation on one line; under the title at accessibility sizes, where the pending value is long.
    private func baselineRow(_ row: BaselineRow) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout())
        return layout {
            Text(row.title)
                .foregroundStyle(PulsePalette.text2)
            if !isLarge { Spacer(minLength: 8) }
            baselineValue(row, isLarge: isLarge)
        }
        .font(.subheadline)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func baselineValue(_ row: BaselineRow, isLarge: Bool) -> some View {
        HStack(spacing: 8) {
            Text(row.value)
                .font(row.isPending ? .subheadline : .body.weight(.bold).monospacedDigit())
                .multilineTextAlignment(isLarge ? .leading : .trailing)
                .foregroundStyle(row.isPending ? PulsePalette.text2 : PulsePalette.text)
            if let deviation = row.deviation {
                Text(deviation)
                    .font(.body.monospacedDigit())
                    .foregroundStyle(PulsePalette.muted)
            }
        }
    }

    private static var baselineNote: String {
        String(
            localized: """
                Pas de période d'apprentissage : Pulse compare chaque nuit à tes 14 dernières, et la ligne de \
                base se précise au fil des semaines.
                """,
            bundle: .module)
    }

    private static var estimateNote: String {
        String(
            localized: """
                Ce score est une estimation. Pulse construira ta ligne de base au fil de tes nuits, dès \
                qu'Apple Santé aura des données à lire.
                """,
            bundle: .module)
    }

    // MARK: - Notification

    /// On by default: the iOS prompt, at the bottom button, remains the real consent. When off, the card says where to turn it
    /// back on; when iOS has denied it, it says so too, and VoiceOver announces it (focus stayed on the bottom button).
    private var notificationCard: some View {
        let note = OnboardingCopy.notificationNote(isOn: model.notifyWhenScoreReady, declined: model.notificationsDeclined)
        return ObsidianCard {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $model.notifyWhenScoreReady) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Me prévenir quand mon score est prêt", bundle: .module))
                            .font(.subheadline.weight(.bold))
                        Text(String(localized: "Une notification le matin, dès que ta nuit est lue.", bundle: .module))
                            .font(.footnote)
                            .foregroundStyle(PulsePalette.text2)
                    }
                }
                .tint(Color(PulsePalette.accent(for: theme).accent))
                if let note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(model.notificationsDeclined ? PulsePalette.text2 : PulsePalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(OnboardingIdentifiers.notificationNote)
                }
            }
        }
        .pulseAnnounce(model.notificationsDeclined ? note : nil)
    }
}

// MARK: - Hevy import

extension ScoredView {
    /// « Tu viens d'une autre app ? »: the same import flow as the Session tab, in a sheet. Optional: nothing changes for
    /// whoever does not open it.
    fileprivate func hevyImport(_ train: TrainEnvironment) -> some View {
        Button { importsHevy = true } label: { HevyImportOfferLabel() }
            .buttonStyle(PressableButtonStyle())
            .accessibilityIdentifier(OnboardingIdentifiers.hevyImport)
            .sheet(isPresented: $importsHevy) {
                NavigationStack {
                    HevyImportFlow(model: HevyImportModel(environment: train), onFinish: { importsHevy = false })
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(String(localized: "Fermer", bundle: .module)) { importsHevy = false }
                            }
                        }
                }
            }
    }
}
