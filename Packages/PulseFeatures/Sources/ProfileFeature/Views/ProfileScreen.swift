import PhotosFeature
import PulseDesignSystem
import PulseDomain
import PulseServices
import StatsFeature
import SupplementsFeature
import SwiftUI
import TrainFeature

/// Les écrans poussés depuis la page Profil.
enum ProfileDestination: Hashable {
    case weight
    case bodyPhotos
    case supplements
    case settings
    case myData
    /// L'historique des douleurs en cours d'année (#245).
    case pains
    /// La fiche d'un levé du mur des records, ouverte sur sa progression.
    case exercise(ExerciseReference)
}

/// L'onglet Profil (spec M7 §13) : l'en-tête, les deux tuiles, le poids (et les photos de corps), le mur des records, la vitrine
/// des badges, puis les liens vers Statistiques, Compléments, Paramètres et Mes données.
public struct ProfileScreen: View {
    private let model: ProfileModel
    private let supplements: SupplementsModel
    /// Les écrans de l'app (diagnostic, debug, confirmation de suppression), pour Paramètres et Mes données.
    private let screens: ProfileAppScreens
    private let onOpenStats: () -> Void
    private let onOpenRecords: () -> Void
    /// Part une fois tout supprimé depuis Mes données.
    private let onErased: () async -> Void
    /// Vrai quand un rappel de photos touché demande l'écran Photos de corps : la pile y revient, puis le remet à faux.
    @Binding private var opensBodyPhotos: Bool
    @State private var path = NavigationPath()
    /// Le bilan de l'année, ouvert en plein écran depuis sa ligne.
    @State private var yearReview: YearReviewModel?

    public init(model: ProfileModel, supplements: SupplementsModel, screens: ProfileAppScreens,
                opensBodyPhotos: Binding<Bool> = .constant(false), onOpenStats: @escaping () -> Void,
                onOpenRecords: @escaping () -> Void, onErased: @escaping () async -> Void) {
        self.model = model
        self.supplements = supplements
        self.screens = screens
        _opensBodyPhotos = opensBodyPhotos
        self.onOpenStats = onOpenStats
        self.onOpenRecords = onOpenRecords
        self.onErased = onErased
    }

    public var body: some View {
        NavigationStack(path: $path) {
            content
                .pulseScreenBackground(aura: 0.5)
                .hidingNavigationBar()
                .navigationDestination(for: ProfileDestination.self) { destination($0) }
        }
        .presentsYearReview($yearReview)
        .task {
            if !model.hasLoaded { await model.load() }
        }
        // Au lancement à froid, la demande arrive avant l'onglet : `initial` la traite dès qu'il apparaît.
        .onChange(of: opensBodyPhotos, initial: true) { _, opens in
            guard opens else { return }
            opensBodyPhotos = false
            showBodyPhotos()
        }
    }

    /// Ramène la pile à l'écran Photos de corps seul, qui demande Face ID à son apparition comme depuis la ligne du profil.
    private func showBodyPhotos() {
        guard model.environment.offersBodyPhotos else { return }
        var photos = NavigationPath()
        photos.append(ProfileDestination.bodyPhotos)
        if path != photos { path = photos }
    }

    private var content: some View {
        let calendar = model.environment.calendar
        let today = model.environment.now()
        return ScrollView {
            VStack(alignment: .leading, spacing: PulseMetrics.spacing) {
                ProfileHeader(summary: model.summary, calendar: calendar)
                if let message = model.errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PulsePalette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let summary = model.summary {
                    ProfileTiles(summary: summary)
                    WeightCard(trend: model.body?.trend, targetWeightKg: model.body?.targetWeightKg, calendar: calendar,
                               today: today)
                    if model.environment.offersBodyPhotos {
                        BodyPhotosLink()
                    }
                    RecordsWall(lifts: summary.wallLifts, runs: summary.runs, calendar: calendar, today: today,
                                opensLifts: model.environment.train != nil, onOpenRecords: onOpenRecords)
                    BadgeShelfSection(shelf: summary.badges, calendar: calendar, today: today)
                } else if !model.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                        .accessibilityLabel(String(localized: "Chargement du profil", bundle: .module))
                }
                ProfileLinks(syncWarning: model.syncWarning, offersPains: model.environment.pains != nil, onOpenStats: onOpenStats) {
                    if let summary = model.yearSummary, let service = model.environment.yearReview {
                        YearReviewRow(summary: summary, calendar: calendar) {
                            yearReview = YearReviewModel(service: service, year: summary.year, calendar: calendar)
                        }
                    }
                }
            }
            .padding(PulseMetrics.spacing)
        }
        .refreshable { await model.load() }
        .pulseAnnounceOnce(model.errorMessage, id: model.failureCount, isError: true)
    }

    @ViewBuilder
    private func destination(_ destination: ProfileDestination) -> some View {
        switch destination {
        case .supplements:
            SupplementsView(model: supplements)
        case .weight:
            // Chaque pesée enregistrée ou supprimée relit la page : tuile et carte Poids suivent.
            WeightScreen(environment: model.environment, profileBody: model.body) { [model] in await model.load() }
        case .bodyPhotos:
            if let service = model.environment.bodyPhotos, let authentication = model.environment.ownerAuthentication {
                BodyPhotosScreen(service: service, authentication: authentication,
                                 lock: model.environment.bodyPhotoLock, reminders: model.environment.bodyPhotoReminders,
                                 calendar: model.environment.calendar, now: model.environment.now)
            }
        case .settings:
            // Un réglage enregistré part vers l'app (thème, prénom) ; la page ne se relit que pour un prénom changé.
            SettingsScreen(environment: model.environment, screens: screens) { [model] profile in
                Task { await model.settingsSaved(profile) }
            }
        case .myData:
            MyDataScreen(environment: model.environment, screens: screens, onErased: onErased)
        case .pains:
            if let pains = model.environment.pains {
                PainsScreen(service: pains, calendar: model.environment.calendar, now: model.environment.now)
            }
        case .exercise(let reference):
            if let train = model.environment.train {
                ExerciseSheetView(model: Self.progressionSheet(train: train, reference: reference))
            }
        }
    }

    /// La fiche d'un exercice, ouverte sur l'onglet Progression, comme depuis Stats → Records.
    private static func progressionSheet(train: TrainEnvironment, reference: ExerciseReference) -> ExerciseSheetModel {
        let sheet = ExerciseSheetModel(environment: train, reference: reference)
        sheet.tab = .progression
        return sheet
    }
}

/// La ligne « Photos de corps », juste sous la carte Poids : un cadenas, l'écran verrouillé s'ouvre au toucher.
struct BodyPhotosLink: View {
    var body: some View {
        NavigationLink(value: ProfileDestination.bodyPhotos) {
            PulseRow(systemImage: "lock.fill", title: String(localized: "Photos de corps", bundle: .module),
                     detail: String(localized: "Privées, sur cet iPhone seulement", bundle: .module))
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// L'en-tête : l'initiale dans une pastille, le prénom (ou « Ton profil ») et les séances depuis la première.
private struct ProfileHeader: View {
    let summary: ProfileSummary?
    let calendar: Calendar
    @ScaledMetric(relativeTo: .largeTitle) private var badgeSize: CGFloat = 56
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// La pastille à côté du prénom ; aux tailles d'accessibilité, au-dessus, et le prénom passe à la ligne sans rétrécir.
    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 14))
        return VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "Profil", bundle: .module))
                .pulseEyebrow(PulsePalette.text2)
            layout {
                initial
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(PulseFont.title(.largeTitle, weight: .semibold))
                        .tracking(-0.6)
                        .foregroundStyle(PulsePalette.text)
                        .lineLimit(isLarge ? nil : 1)
                        .minimumScaleFactor(isLarge ? 1 : 0.6)
                    if let summary {
                        Text(ProfileText.sessionsSince(summary.sessionsTotal, firstSession: summary.firstSession,
                                                       calendar: calendar))
                            .font(.subheadline)
                            .foregroundStyle(PulsePalette.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(ProfileIdentifiers.screen)
    }

    private var spoken: String {
        let sessions = summary.map {
            ProfileText.sessionsSinceSpoken($0.sessionsTotal, firstSession: $0.firstSession, calendar: calendar)
        }
        return ProfileText.headerSpoken(name: name, sessions: sessions)
    }

    private var firstName: String? {
        summary?.firstName.flatMap { $0.isEmpty ? nil : $0 }
    }

    private var name: String {
        firstName ?? String(localized: "Ton profil", bundle: .module)
    }

    /// L'initiale en creux dans une pastille d'encre ; une silhouette sans prénom.
    private var initial: some View {
        Group {
            if let letter = firstName?.first {
                Text(String(letter).uppercased())
                    .font(PulseFont.title(.title, weight: .semibold))
            } else {
                Image(systemName: "person.fill")
                    .font(.title2.weight(.semibold))
            }
        }
        .foregroundStyle(PulsePalette.page)
        .frame(width: min(badgeSize, 80), height: min(badgeSize, 80))
        .background(Circle().fill(PulsePalette.ink))
        .accessibilityHidden(true)
    }
}

extension View {
    /// L'onglet a son propre en-tête : la barre de navigation n'apparaît que sur les écrans poussés. Sans effet sur Mac.
    func hidingNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
}
