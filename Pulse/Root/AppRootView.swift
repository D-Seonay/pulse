import AppIntents
import OnboardingFeature
import PulseDesignSystem
import PulseDomain
import SwiftUI
import TodayFeature
import TrainFeature

/// The root: loading screen, onboarding until the profile is finished, then the tabs; a separate screen when the
/// storage is unavailable. In the profile appearance (light by default), except the live session, always black.
struct AppRootView: View {
    @State private var model: AppRootModel
    let router: AppRouter
    @Environment(\.scenePhase) private var scenePhase

    init(dependencies: AppDependencies, router: AppRouter, sessionIntents: SessionIntentWiring? = nil) {
        _model = State(initialValue: AppRootModel(dependencies: dependencies, sessionIntents: sessionIntents,
                                                  launchAppearance: dependencies.launchAppearance))
        self.router = router
    }

    var body: some View {
        content
            // Light, dark or the system one, from the profile setting (issue #185). The live session and its recap stay black
            // whatever the choice (spec M4 §14.2): they impose their own appearance.
            .windowAppearance(model.appearance)
            .tint(Color(PulsePalette.accent(for: model.theme).accent))
            // In dark, the accent is almost white: switches get a gray track there, where their white knob shows.
            .toggleStyle(PulseSwitchToggleStyle())
            .environment(\.pulseTheme, model.theme)
            .environment(\.muscleMapFigure, model.muscleMapFigure)
            .task { await model.load() }
            // A widget or control link, or a program link: the page of the site (universal link) or its button.
            .onOpenURL { router.open($0) }
            // Anonymous usage statistics: each return to the foreground, the launch included (docs/analytics.md).
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { model.dependencies.reportAppOpen() }
            }
            .onChange(of: scenePhase) { _, phase in
                // When leaving the app, Siri receives the supplement names, maybe edited, for « J'ai pris ma créatine ».
                if phase == .background { PulseShortcuts.updateAppShortcutParameters() }
                // Each return to the foreground reloads the session in progress, « Aujourd'hui » and « Séance », whatever the tab.
                guard phase == .active else { return }
                Task { await model.becameActive() }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.destination {
        case .loading:
            LoadingView()
        case .storageUnavailable:
            StorageUnavailableView(canRetry: model.canRetryStorage, fromNewerBuild: model.storageIsFromNewerBuild) {
                await model.retryStorage()
            }
        case .onboarding:
            if let onboarding = model.onboarding {
                OnboardingFlowView(model: onboarding)
                    .id(ObjectIdentifier(onboarding))
                    .onChange(of: onboarding.isFinished, initial: true) { _, finished in
                        guard finished else { return }
                        // After a full erase, the tabs start again from « Aujourd'hui ». A « Séance du jour », « Pourquoi » or run request
                        // made during onboarding is forgotten: it does not launch anything minutes later.
                        router.dropPendingRequests()
                        router.open(.today)
                        model.onboardingFinished()
                    }
            }
        case .main:
            if let today = model.today, let train = model.train, let planning = model.planning, let stats = model.stats,
               let profile = model.profileModel, let liveSession = model.liveSession, let pastSession = model.pastSession,
               let supplements = model.supplements, let run = model.run, let mixed = model.mixed {
                MainTabView(dependencies: model.dependencies, router: router, today: today, train: train, planning: planning,
                            stats: stats, profile: profile, liveSession: liveSession, run: run, mixed: mixed,
                            pastSession: pastSession, supplements: supplements) {
                    await model.dataErased()
                }
                .id(ObjectIdentifier(today))
            }
        }
    }
}

/// While the profile is being read: the app background and a discreet indicator.
private struct LoadingView: View {
    var body: some View {
        ZStack {
            PulsePalette.background.ignoresSafeArea()
            ProgressView()
                .accessibilityLabel(String(localized: "Chargement"))
        }
    }
}

#if DEBUG
#Preview("Loading, accessibility 3") {
    LoadingView()
        .dynamicTypeSize(.accessibility3)
}
#endif
