import PulseDesignSystem
import PulseDomain
import PulseServices
import SwiftUI

/// Les chiffres de la course en cours : le temps en mouvement (rafraîchi chaque seconde depuis le départ et les pauses), la
/// distance, l'allure du km en cours et la moyenne, la progression de l'objectif et la FC. Les gros chiffres suivent la taille du
/// texte, plafonnée pour tenir dans l'écran. Ils sont en `.light`, pas en `.thin` comme `PulseFont.score` : l'écran se lit d'un
/// coup d'œil en courant, souvent en plein soleil, où un trait fin s'efface.
struct RunLiveMetrics: View {
    let snapshot: RunSnapshot
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 88
    @ScaledMetric(relativeTo: .title) private var distanceSize: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: PulseSpacing.xs) {
                time
                distance
            }
            VStack(spacing: 6) {
                paces
                if let target = snapshot.launch.paceTarget { paceTarget(target) }
            }
            if snapshot.targetProgress != nil { RunProgressBar(snapshot: snapshot) }
            if let bpm = snapshot.heartRate { heartRate(bpm) }
        }
    }

    // MARK: Temps et distance

    private var time: some View {
        TimelineView(.periodic(from: snapshot.startedAt, by: 1)) { context in
            let seconds = Int(RunClock.movingSeconds(from: snapshot.startedAt, pauses: snapshot.pauses, at: context.date))
            Text(RunText.elapsed(seconds: seconds))
                .font(PulseFont.value(size: min(timeSize, 140), weight: .light))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(PulsePalette.text)
                .accessibilityLabel(String(localized: "Temps en mouvement", bundle: .module))
                .accessibilityValue(RunText.elapsedSpoken(seconds: seconds))
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier(RunIdentifiers.elapsed)
        }
    }

    private var distance: some View {
        Text(RunText.liveDistance(snapshot.distanceMeters))
            .font(PulseFont.value(size: min(distanceSize, 80), weight: .light))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(PulsePalette.run)
            .accessibilityLabel(String(localized: "Distance", bundle: .module))
            .accessibilityValue(RunText.distanceSpoken(snapshot.distanceMeters)
                                ?? String(localized: "non mesurée", bundle: .module))
            .accessibilityIdentifier(RunIdentifiers.distance)
    }

    // MARK: Allures

    /// Côte à côte, l'une sous l'autre aux tailles de texte d'accessibilité.
    private var paces: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: PulseSpacing.md)) : AnyLayout(HStackLayout(alignment: .top, spacing: PulseSpacing.md))
        return layout {
            pace(snapshot.currentKilometerPace, name: String(localized: "allure km", bundle: .module),
                 spokenName: String(localized: "Allure du kilomètre en cours", bundle: .module))
            pace(snapshot.averagePace, name: String(localized: "moyenne", bundle: .module),
                 spokenName: String(localized: "Allure moyenne", bundle: .module))
        }
    }

    private func pace(_ seconds: Int?, name: String, spokenName: String) -> some View {
        VStack(spacing: PulseSpacing.xxs) {
            Text(RunText.pace(seconds))
                .font(PulseFont.value(.title2))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(name)
                .pulseEyebrow()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenName)
        .accessibilityValue(RunText.paceSpoken(seconds))
    }

    /// La fourchette de l'allure cible, sous les allures : discrète, en gris, la couleur signal reste à la distance.
    private func paceTarget(_ target: RunPaceTarget) -> some View {
        Text(RunText.paceTargetLine(target))
            .font(PulseFont.value(.subheadline))
            .foregroundStyle(PulsePalette.text2)
            .accessibilityLabel(RunText.paceTargetSpoken(target))
            .accessibilityIdentifier(RunIdentifiers.paceTarget)
    }

    // MARK: FC

    private func heartRate(_ bpm: Double) -> some View {
        Label {
            Text(RunText.heartRate(bpm)).font(PulseFont.value(.title3))
        } icon: {
            Image(systemName: "heart.fill").accessibilityHidden(true)
        }
        .foregroundStyle(PulsePalette.text2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Fréquence cardiaque", bundle: .module))
        .accessibilityValue(RunText.heartRateSpoken(bpm))
    }
}

/// Progress toward the goal: a bar in the run's ink and what is left (« reste 5:45 », « reste 0,62 km », « Objectif atteint »),
/// refreshed every second for a time goal. Full once the goal is reached.
struct RunProgressBar: View {
    let snapshot: RunSnapshot

    var body: some View {
        TimelineView(.periodic(from: snapshot.startedAt, by: 1)) { context in
            let seconds = RunClock.movingSeconds(from: snapshot.startedAt, pauses: snapshot.pauses, at: context.date)
            let launch = snapshot.launch
            let progress = launch.targetProgress(movingSeconds: seconds, distanceMeters: snapshot.distanceMeters)
                ?? snapshot.targetProgress ?? 0
            bar(fraction: min(max(progress, 0), 1),
                left: RunText.goalLeft(launch, movingSeconds: seconds, distanceMeters: snapshot.distanceMeters)
                    ?? RunText.percent(progress),
                spoken: RunText.goalLeftSpoken(launch, movingSeconds: seconds, distanceMeters: snapshot.distanceMeters)
                    ?? RunText.percent(progress))
        }
    }

    private func bar(fraction: Double, left: String, spoken: String) -> some View {
        HStack(spacing: PulseSpacing.md) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(PulsePalette.runSoft)
                    Capsule().fill(PulsePalette.run)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: 8)
            .pulseAnimation(.easeOut(duration: 0.4), value: fraction)
            Text(left)
                .font(PulseFont.value(.headline))
                .monospacedDigit()
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Progression de l'objectif", bundle: .module))
        .accessibilityValue(spoken)
    }
}
