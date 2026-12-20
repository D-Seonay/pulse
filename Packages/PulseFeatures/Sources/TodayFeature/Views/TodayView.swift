import CheckInFeature
import NightFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import SupplementsFeature
import SwiftUI

/// L'onglet « Aujourd'hui » : en-tête, carte de récupération (ou check-in), séance du jour, charge d'entraînement et tendances,
/// avec sa feuille de mobilité et l'écran « Pourquoi », poussé dans sa pile de navigation. L'action principale du jour
/// (`TodayPrimaryAction` : « Démarrer », la mobilité, la course ou la reprise) est ancrée en bas de l'écran : elle reste sous
/// le pouce, quelle que soit la position du défilement. « Démarrer » rend la séance à lancer à l'app, qui ouvre l'écran en
/// direct ; « Reprendre la séance » lui demande de rouvrir celle en cours ; « Démarrer la course » rend la course à lancer.
/// La carte Compléments, sous la séance, ouvre l'écran Compléments dans la même pile.
public struct TodayView: View {
    private let model: TodayModel
    private let supplements: SupplementsModel?
    private let onOpenProfile: () -> Void
    private let onStartSession: (SessionLaunch) -> Void
    private let onResumeSession: () -> Void
    private let onStartRun: (RunLaunch) -> Void
    /// Sans programme, « Créer une routine » : l'app ouvre l'onglet Séance.
    private let onCreateRoutine: () -> Void
    /// Une séance rattrapée depuis la carte change le plan : l'app replanifie les rappels qui en dépendent.
    private let onPlanChanged: () -> Void
    /// « Voir le bilan » de l'entrée du dimanche soir et du lundi : l'app ouvre le bilan de cette semaine (son lundi). Sans lui,
    /// l'entrée n'apparaît pas.
    private let onOpenWeekReview: ((Date) -> Void)?
    /// L'écran Compléments poussé ; l'app le tient pour qu'un rappel touché l'ouvre. Sans lui, l'accueil garde le sien.
    private let showsSupplements: Binding<Bool>?
    @State private var localShowsSupplements = false
    /// Le modèle de l'écran Nuit, créé au toucher de la tuile Sommeil : il garde la nuit affichée tant que l'écran reste poussé.
    @State private var nightModel: NightModel?
    /// Le carnet, créé au toucher du lien de la carte « Hier soir » : il garde ses pages tant qu'il reste poussé.
    @State private var carnetModel: CarnetModel?

    public init(model: TodayModel, supplements: SupplementsModel? = nil, showsSupplements: Binding<Bool>? = nil,
                onOpenProfile: @escaping () -> Void, onStartSession: @escaping (SessionLaunch) -> Void,
                onResumeSession: @escaping () -> Void, onStartRun: @escaping (RunLaunch) -> Void = { _ in },
                onCreateRoutine: @escaping () -> Void = {}, onPlanChanged: @escaping () -> Void = {},
                onOpenWeekReview: ((Date) -> Void)? = nil) {
        self.model = model
        self.supplements = supplements
        self.showsSupplements = showsSupplements
        self.onOpenProfile = onOpenProfile
        self.onStartSession = onStartSession
        self.onResumeSession = onResumeSession
        self.onStartRun = onStartRun
        self.onCreateRoutine = onCreateRoutine
        self.onPlanChanged = onPlanChanged
        self.onOpenWeekReview = onOpenWeekReview
    }

    public var body: some View {
        @Bindable var model = model
        NavigationStack {
            content
                .pulseScreenBackground()
                .pulseDockedAction(isPresented: model.primaryAction != nil) {
                    if let action = model.primaryAction {
                        TodayPrimaryButton(action: action, perform: perform)
                    }
                }
                .pulseAnimation(.snappy, value: model.primaryAction)
                .hidingNavigationBar()
                .navigationDestination(isPresented: $model.isShowingWhy) {
                    WhyView(model: model, onStart: startSessionFromWhy, onResume: resumeSessionFromWhy)
                }
                .navigationDestination(isPresented: isShowingSupplements) {
                    if let supplements { SupplementsView(model: supplements) }
                }
                .navigationDestination(isPresented: $model.isShowingNight) {
                    if let nightModel {
                        NightScreen(model: nightModel)
                            // Le passage du jour vient de relire Apple Santé : la nuit arrivée entre-temps s'affiche (#208).
                            .onChange(of: model.lastSync) { Task { await nightModel.load() } }
                    }
                }
                .navigationDestination(isPresented: $model.isShowingCarnet) {
                    if let carnetModel { CarnetView(model: carnetModel) }
                }
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .mobility: MobilitySheet()
            case .painReport:
                if let form = model.pain.form {
                    NavigationStack {
                        PainEpisodeSheet(form: form, calendar: model.environment.calendar, now: model.environment.now(),
                                         onCancel: model.closePainReport,
                                         onSave: { Task { await model.savePainReport() } })
                    }
                }
            }
        }
        // Le score qui arrive ou change sous le focus (lecture Santé, check-in validé) est dit à voix haute.
        .onChange(of: model.score) { old, new in
            if let announcement = TodayModel.scoreAnnouncement(old: old, new: new) {
                PulseAnnouncement.post(announcement)
            }
        }
        // Un rappel de coucher touché ouvre l'écran Nuit ; sans nuit dans le cache, l'accueil reste affiché.
        .onChange(of: model.nightRequests) {
            if model.canOpenNight { openNight() }
        }
        // Le retour au premier plan est rafraîchi par la racine de l'app, quel que soit l'onglet affiché.
        .task {
            await model.refresh()
            await supplements?.load()
        }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: PulseMetrics.spacing) {
                TodayHeader(model: model, onOpenProfile: onOpenProfile)
                recoveryOrCheckIn
                if let episode = model.painFollowUp {
                    PainFollowUpCard(episode: episode, advisesConsulting: model.advisesConsulting(episode),
                                     errorMessage: model.pain.followUpError, isAnswering: model.pain.isAnswering,
                                     onAnswer: { answer in Task { await model.answerPainFollowUp(answer) } })
                }
                SessionCard(model: model, onWhy: model.openWhy, onResume: onResumeSession, onStartRun: onStartRun,
                            onCreateRoutine: onCreateRoutine, onStartWithoutCheckIn: startSession,
                            onPlanChanged: onPlanChanged)
                if model.offersPainReport {
                    PainCard(model: model)
                }
                if let review = model.blockReview {
                    BlockEndCard(review: review, errorMessage: model.blockEnd.error, isRelaunching: model.blockEnd.isRelaunching,
                                 onRelaunch: { Task { await model.relaunchBlock() } }, onLater: model.postponeBlockReview)
                }
                if let offer = model.deloadOffer {
                    DeloadOfferCard(offer: offer, errorMessage: model.deloadErrorMessage) { accepted in
                        Task { await model.decideDeload(accepted) }
                    }
                }
                if let onOpenWeekReview {
                    WeekReviewEntry(now: model.environment.now(), calendar: model.environment.calendar, onOpen: onOpenWeekReview)
                }
                if let supplements {
                    SupplementsCard(model: supplements) { isShowingSupplements.wrappedValue = true }
                }
                if let journal = model.journal {
                    JournalCard(model: journal, onOpenCarnet: openCarnet)
                }
                PulseSectionHeader(String(localized: "Tendances", bundle: .module))
                LoadCard(content: model.load)
                TrendTilesView(tiles: model.trends, onOpenSleep: openNightAction)
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable {
            await model.refresh()
            await supplements?.load()
        }
    }

    /// L'action de la tuile Sommeil, seulement quand elle montre une nuit. Propriété typée plutôt qu'un ternaire sur une
    /// référence de méthode : le compilateur Release échoue sur ce dernier (voir PlanningView, 969406b).
    private var openNightAction: (() -> Void)? {
        guard model.canOpenNight else { return nil }
        return { openNight() }
    }

    /// Pousse l'écran Nuit sur la nuit qui s'est terminée ce matin (ou la plus récente).
    private func openNight() {
        let environment = model.environment
        nightModel = NightModel(service: environment.nights, initialDay: environment.now(), calendar: environment.calendar)
        model.isShowingNight = true
    }

    /// Pousse le carnet, sur une lecture neuve.
    private func openCarnet() {
        carnetModel = model.makeCarnet()
        model.isShowingCarnet = carnetModel != nil
    }

    private var isShowingSupplements: Binding<Bool> {
        showsSupplements ?? $localShowsSupplements
    }

    /// Le bouton ancré : « Démarrer » lance la séance de la carte, la mobilité ouvre sa feuille, la course part, la séance en
    /// cours se rouvre.
    private func perform(_ action: TodayPrimaryAction) {
        switch action {
        case .startSession: startSession()
        case .startMobility: model.startMobility()
        case .startRun(let launch): onStartRun(launch)
        case .resumeSession: onResumeSession()
        }
    }

    private func startSession() {
        if let launch = model.shownSessionLaunch() {
            onStartSession(launch)
        }
    }

    /// Depuis l'écran « Pourquoi » : la séance s'ouvre en plein écran et l'écran se referme derrière elle, l'accueil revient
    /// à la fin de la séance.
    private func startSessionFromWhy() {
        model.closeWhy()
        startSession()
    }

    private func resumeSessionFromWhy() {
        model.closeWhy()
        onResumeSession()
    }

    /// L'accès à Apple Santé n'a jamais été demandé (étape passée à l'onboarding) : la bannière du check-in offre de le
    /// connecter ; `nil` sinon, la bannière parle des données de nuit qui manquent.
    private var healthOffer: CheckInHealthOffer? {
        guard !model.healthAccessRequested else { return nil }
        return CheckInHealthOffer(connect: { Task { await model.connectHealth() } }, isConnecting: model.isConnectingHealth,
                                  errorMessage: model.healthAccessError)
    }

    /// Les données ne suffisent pas : le check-in prend la place de la carte de récupération, la séance reste dessous. Il porte
    /// son titre de section, comme les Tendances : avec ou sans la bannière Santé, l'accueil dit ce qu'il demande. L'erreur
    /// d'enregistrement s'affiche juste au-dessus du bouton du check-in.
    @ViewBuilder
    private var recoveryOrCheckIn: some View {
        if case .needsCheckIn(let missing) = model.score {
            VStack(alignment: .leading, spacing: PulseSpacing.md) {
                PulseSectionHeader(String(localized: "Check-in du matin", bundle: .module))
                CheckInView(form: model.checkIn, scrollable: false, errorMessage: model.errorMessage,
                            isSubmitting: model.isSubmittingCheckIn, healthOffer: healthOffer, missing: missing) { _ in
                    Task { await model.submitCheckIn() }
                }
            }
            // Le message apparaît sous le focus, sur un conteneur qui reste là : l'annonce suit son changement.
            .pulseAnnounceError(model.errorMessage)
            .pulseAnnounceError(model.healthAccessError)
        } else {
            RecoveryCard(score: model.score, factors: model.factors, marker: model.marker, spokenMarker: model.spokenMarker,
                         onWhy: model.openWhy, isLoading: model.isLoading, scoreFailed: model.scoreFailed)
        }
    }
}

/// L'action principale du jour, ancrée en bas de l'écran : son libellé, son icône, et l'identifiant qu'elle portait dans la carte.
private struct TodayPrimaryButton: View {
    let action: TodayPrimaryAction
    let perform: (TodayPrimaryAction) -> Void

    var body: some View {
        Button {
            perform(action)
        } label: {
            Label(action.title, systemImage: action.systemImage)
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityIdentifier(action.identifier)
    }
}

/// « Bonjour Mathéo », la date, la pastille « Synchro 08:00 » qui relance la lecture et le bouton du profil.
private struct TodayHeader: View {
    let model: TodayModel
    let onOpenProfile: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: PulseSpacing.sm) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.dateText)
                        .pulseEyebrow(PulsePalette.text2)
                    Text(model.greeting)
                        .font(PulseFont.title(.largeTitle, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(PulsePalette.text)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: PulseSpacing.sm)
                profileButton
            }
            syncPill
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var profileButton: some View {
        Button(action: onOpenProfile) {
            IconChip(systemName: "person", size: PulseMetrics.minTapTarget)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(String(localized: "Profil", bundle: .module))
    }

    private var syncPill: some View {
        Button {
            Task { await model.refresh() }
        } label: {
            HStack(spacing: PulseSpacing.sm) {
                // Pendant la lecture, un indicateur à la place du point : la touche a bien été prise en compte.
                if model.isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: 12, height: 12)
                } else {
                    Circle()
                        .fill(model.lastSyncText == nil ? PulsePalette.muted : PulsePalette.text)
                        .frame(width: 6, height: 6)
                }
                Text(syncText)
                    .pulseEyebrow(PulsePalette.text2)
            }
            .padding(.horizontal, PulseSpacing.md)
            .frame(minHeight: 32)
            .background(PulsePalette.surface.opacity(0.6), in: Capsule())
            .overlay(Capsule().strokeBorder(PulsePalette.strokeStrong, lineWidth: 1))
            // La pastille reste à 32 points ; la cible tactile monte à 44.
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(model.isLoading)
        .accessibilityLabel(model.syncAccessibilityText)
        .accessibilityValue(model.isLoading ? String(localized: "Lecture en cours", bundle: .module) : "")
        .accessibilityHint(String(localized: "Relit tes données Apple Santé", bundle: .module))
    }

    private var syncText: String {
        guard let time = model.lastSyncText else { return String(localized: "Pas encore synchronisé", bundle: .module) }
        return String(localized: "Synchro \(time)", bundle: .module)
    }
}

private extension View {
    /// L'accueil a son propre en-tête : la barre de navigation n'apparaît que sur l'écran poussé. Sans effet sur Mac.
    func hidingNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
}
